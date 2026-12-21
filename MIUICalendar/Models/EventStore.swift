import Foundation
import Observation

@MainActor
@Observable
final class EventStore {
    private(set) var events: [CalendarEvent] = []
    private(set) var categories: [EventCategory] = EventCategory.defaults
    private(set) var lastError: String?
    private(set) var loadFailure: String?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let encoder = JSONEncoder()
    @ObservationIgnored private let decoder = JSONDecoder()

    private struct Payload: Codable {
        var version: Int
        var events: [CalendarEvent]
        var categories: [EventCategory]
    }

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? EventStore.defaultFileURL()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        decoder.dateDecodingStrategy = .iso8601
        load(allowMissing: true)
    }

    static func defaultFileURL() -> URL {
        let manager = FileManager.default
        let folder = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? manager.temporaryDirectory
        let directory = folder.appendingPathComponent("MIUICalendar", isDirectory: true)
        try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("events.json")
    }

    func retryLoad() {
        guard loadFailure != nil else { return }
        load(allowMissing: false)
    }

    private func load(allowMissing: Bool) {
        do {
            let data = try Data(contentsOf: fileURL)
            let payload = try decoder.decode(Payload.self, from: data)
            guard payload.version == 1 else {
                blockWrites("日程文件版本 \(payload.version) 不受支持。")
                return
            }
            events = payload.events
            categories = payload.categories.isEmpty ? EventCategory.defaults : payload.categories
            loadFailure = nil
            lastError = nil
        } catch let error as CocoaError where allowMissing && error.code == .fileReadNoSuchFile {
            // Only a missing file on first launch represents a new calendar.
            return
        } catch {
            blockWrites("读取日程失败：\(error.localizedDescription)")
        }
    }

    private func blockWrites(_ reason: String) {
        loadFailure = reason + " 已暂停写入并保留原文件，请在设置中重试读取。"
        lastError = loadFailure
    }

    // Publish a change only after the entire replacement has reached disk.
    private func commit(events: [CalendarEvent], categories: [EventCategory]) -> Bool {
        guard loadFailure == nil else { return false }
        do {
            let payload = Payload(version: 1, events: events, categories: categories)
            let data = try encoder.encode(payload)
            try data.write(to: fileURL, options: .atomic)
            if self.events != events { self.events = events }
            if self.categories != categories { self.categories = categories }
            lastError = nil
            return true
        } catch {
            lastError = "保存日程失败：\(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func add(_ event: CalendarEvent) -> Bool {
        var copy = event
        copy.updatedAt = Date()
        return commit(events: events + [copy], categories: categories)
    }

    func importEvents(_ candidates: [CalendarEvent]) -> Int? {
        guard loadFailure == nil else { return nil }
        var known = Set(events.map(\.icsUID))
        let additions = candidates.filter { known.insert($0.icsUID).inserted }
        guard !additions.isEmpty else { return 0 }
        return commit(events: events + additions, categories: categories) ? additions.count : nil
    }

    @discardableResult
    func update(_ event: CalendarEvent) -> Bool {
        guard loadFailure == nil else { return false }
        guard let index = events.firstIndex(where: { $0.id == event.id }) else {
            lastError = "找不到要修改的日程。"
            return false
        }
        var next = events
        next[index] = event
        next[index].updatedAt = Date()
        return commit(events: next, categories: categories)
    }

    @discardableResult
    func delete(id: UUID) -> Bool {
        commit(events: events.filter { $0.id != id }, categories: categories)
    }

    @discardableResult
    func deleteAll() -> Bool {
        commit(events: [], categories: categories)
    }

    func event(id: UUID) -> CalendarEvent? {
        events.first { $0.id == id }
    }

    func category(id: String) -> EventCategory {
        categories.first { $0.id == id } ?? EventCategory.life
    }

    @discardableResult
    func toggleVisibility(id: String) -> Bool {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { return false }
        var next = categories
        next[index].isVisible.toggle()
        return commit(events: events, categories: next)
    }

    var visibleEvents: [CalendarEvent] {
        let hidden = Set(categories.filter { !$0.isVisible }.map(\.id))
        return events.filter { !hidden.contains($0.categoryID) }
    }

    func widgetSnapshot(settings: AppSettings) -> WidgetSnapshot {
        let share = settings.widgetEvents && loadFailure == nil
        return WidgetSnapshot(lunar: settings.showLunar, festivals: settings.showFestivals,
                              badges: settings.showHolidayBadges, clock24: settings.use24Hour,
                              records: share ? visibleEvents.map(WidgetRecord.init) : nil)
    }

    // nil means the file is unreadable. Keep the system's existing reminders.
    var reminderEvents: [CalendarEvent]? {
        guard loadFailure == nil else { return nil }
        return visibleEvents.filter { $0.reminderMinutes != nil }
    }

    func occurrences(from rangeStart: Date, to rangeEnd: Date, visibleOnly: Bool = true) -> [EventOccurrence] {
        let source = visibleOnly ? visibleEvents : events
        return source
            .flatMap { $0.occurrences(from: rangeStart, to: rangeEnd) }
            .sorted {
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.event.trimmedTitle < $1.event.trimmedTitle
            }
    }

    func occurrences(on day: Date) -> [EventOccurrence] {
        let start = CalendarMath.startOfDay(day)
        let end = CalendarMath.add(.day, value: 1, to: start)
        return occurrences(from: start, to: end).sorted {
            if $0.event.isAllDay != $1.event.isAllDay { return $0.event.isAllDay }
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.event.trimmedTitle < $1.event.trimmedTitle
        }
    }

    func hasEvents(on day: Date) -> Bool {
        !occurrences(on: day).isEmpty
    }

    func categories(on day: Date) -> [EventCategory] {
        let visible = occurrences(on: day).map { category(id: $0.event.categoryID) }
        var seen = Set<String>()
        return visible.filter { seen.insert($0.id).inserted }
    }
}
