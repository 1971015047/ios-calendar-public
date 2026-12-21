import Foundation

enum RepeatRule: String, Codable, CaseIterable, Identifiable, Hashable {
    case none
    case daily
    case weekly
    case monthly
    case yearly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "不重复"
        case .daily: return "每天"
        case .weekly: return "每周"
        case .monthly: return "每月"
        case .yearly: return "每年"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .none, .daily: return .day
        case .weekly: return .weekOfYear
        case .monthly: return .month
        case .yearly: return .year
        }
    }
}

struct EventCategory: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var colorHex: UInt32
    var isVisible: Bool

    static let workID = "work"
    static let lifeID = "life"
    static let birthdayID = "birthday"
    static let anniversaryID = "anniversary"

    static let defaults: [EventCategory] = [
        EventCategory(id: workID, name: "工作", colorHex: 0x2F6BFF, isVisible: true),
        EventCategory(id: lifeID, name: "生活", colorHex: 0x34C759, isVisible: true),
        EventCategory(id: birthdayID, name: "生日", colorHex: 0xFF9500, isVisible: true),
        EventCategory(id: anniversaryID, name: "纪念日", colorHex: 0xFF4D4F, isVisible: true)
    ]

    static var life: EventCategory { defaults[1] }
}

enum ReminderMode: String, Codable, CaseIterable {
    case notification, alarm, both

    var usesNotification: Bool { self != .alarm }
    var usesAlarm: Bool { self != .notification }
    var label: String {
        switch self {
        case .notification: return "通知"
        case .alarm: return "闹钟"
        case .both: return "通知和闹钟"
        }
    }
}

struct CalendarEvent: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var notes: String
    var location: String
    var isAllDay: Bool
    var start: Date
    var end: Date
    var categoryID: String
    var reminderMinutes: Int?
    // Absent in v1.3 payloads and standard ICS imports. Never opt these into alarms.
    private var delivery: ReminderMode?
    var reminderMode: ReminderMode {
        get { delivery ?? .notification }
        set { delivery = newValue == .notification ? nil : newValue }
    }
    var repeatRule: RepeatRule
    var externalUID: String?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String = "",
        notes: String = "",
        location: String = "",
        isAllDay: Bool = false,
        start: Date,
        end: Date,
        categoryID: String = EventCategory.lifeID,
        reminderMinutes: Int? = 10,
        repeatRule: RepeatRule = .none,
        externalUID: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.location = location
        self.isAllDay = isAllDay
        self.start = start
        self.end = end
        self.categoryID = categoryID
        self.reminderMinutes = reminderMinutes
        self.repeatRule = repeatRule
        self.externalUID = externalUID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    static func new(on date: Date, defaultReminderMinutes: Int = 10) -> CalendarEvent {
        let day = CalendarMath.startOfDay(date)
        let start = CalendarMath.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        let end = CalendarMath.calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day)
            ?? start.addingTimeInterval(3600)
        return CalendarEvent(
            start: start,
            end: end,
            reminderMinutes: defaultReminderMinutes >= 0 ? defaultReminderMinutes : nil
        )
    }

    // Only adjust a brand new draft for today. Keep the selected date even at midnight.
    mutating func adjustNewStart(now: Date) {
        guard CalendarMath.isSameDay(start, now), !isAllDay else { return }
        let lead = Double(max(0, reminderMinutes ?? 0)) * 60
        guard start.addingTimeInterval(-lead) <= now else { return }
        let target = now.addingTimeInterval(lead + 120)
        let rounded = Date(timeIntervalSince1970: ceil(target.timeIntervalSince1970 / 300) * 300)
        let fallback = Date(timeIntervalSince1970: ceil((now.timeIntervalSince1970 + 60) / 60) * 60)
        let candidate = CalendarMath.isSameDay(rounded, now) ? rounded : fallback
        guard CalendarMath.isSameDay(candidate, now) else { return }
        start = candidate
        end = start.addingTimeInterval(3600)
    }

    var duration: TimeInterval {
        max(end.timeIntervalSince(start), 60)
    }

    var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var icsUID: String {
        externalUID ?? "\(id.uuidString.lowercased())@miuicalendar.local"
    }

    func occurrences(from rangeStart: Date, to rangeEnd: Date) -> [EventOccurrence] {
        guard rangeEnd > rangeStart else { return [] }

        if repeatRule == .none {
            guard end > rangeStart, start < rangeEnd else { return [] }
            return [EventOccurrence(event: self, start: start, end: end)]
        }

        var result: [EventOccurrence] = []
        // Earlier repetitions may still overlap the requested range.
        var index = initialRepeatIndex(for: rangeStart.addingTimeInterval(-duration))
        var emitted = 0
        let calendar = CalendarMath.calendar

        while emitted < 1_000 {
            guard let occurrenceStart = calendar.date(
                byAdding: repeatRule.component,
                value: index,
                to: start
            ) else { break }
            if occurrenceStart >= rangeEnd { break }
            let occurrenceEnd = occurrenceStart.addingTimeInterval(duration)
            if occurrenceEnd > rangeStart {
                result.append(EventOccurrence(event: self, start: occurrenceStart, end: occurrenceEnd))
                emitted += 1
            }
            index += 1
        }
        return result
    }

    private func initialRepeatIndex(for rangeStart: Date) -> Int {
        let calendar = CalendarMath.calendar
        guard rangeStart > start else { return 0 }
        switch repeatRule {
        case .none:
            return 0
        case .daily:
            let days = calendar.dateComponents([.day], from: start, to: rangeStart).day ?? 0
            return max(0, days - 1)
        case .weekly:
            let days = calendar.dateComponents([.day], from: start, to: rangeStart).day ?? 0
            return max(0, days / 7 - 1)
        case .monthly:
            let months = calendar.dateComponents([.month], from: start, to: rangeStart).month ?? 0
            return max(0, months - 1)
        case .yearly:
            let years = calendar.dateComponents([.year], from: start, to: rangeStart).year ?? 0
            return max(0, years - 1)
        }
    }
}

struct EventOccurrence: Identifiable, Hashable {
    let event: CalendarEvent
    let start: Date
    let end: Date

    var id: String {
        "\(event.id.uuidString)-\(Int(start.timeIntervalSince1970))"
    }

    var isAllDay: Bool { event.isAllDay }

    func timedSegments(in days: [Date]) -> [TimelineSegment] {
        guard !isAllDay else { return [] }
        let calendar = CalendarMath.calendar
        return days.enumerated().compactMap { column, day in
            guard let bounds = calendar.dateInterval(of: .day, for: day) else { return nil }
            let lower = max(start, bounds.start)
            let upper = min(end, bounds.end)
            guard lower < upper else { return nil }
            return TimelineSegment(occurrence: self, column: column, start: lower,
                                   end: upper, endsAtMidnight: upper == bounds.end)
        }
    }
}

struct TimelineSegment: Identifiable {
    let occurrence: EventOccurrence
    let column: Int
    let start: Date
    let end: Date
    let endsAtMidnight: Bool

    var id: String { "\(occurrence.id)-\(CalendarMath.dayKey(start))" }
    var startMinute: Int { minuteOfDay(start) }
    var endMinute: Int { endsAtMidnight ? 1440 : minuteOfDay(end) }

    private func minuteOfDay(_ date: Date) -> Int {
        let parts = CalendarMath.calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
