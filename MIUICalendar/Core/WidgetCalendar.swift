import Foundation

// Only the fields used by cards leave the application's private container.
struct WidgetRecord: Codable, Equatable {
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let category: String
    let rule: RepeatRule

    init(_ event: CalendarEvent) {
        title = String(event.trimmedTitle.prefix(100))
        start = event.start
        end = event.end
        allDay = event.isAllDay
        category = event.categoryID
        rule = event.repeatRule
    }

    var event: CalendarEvent {
        CalendarEvent(title: title, isAllDay: allDay, start: start, end: end,
                      categoryID: category, reminderMinutes: nil, repeatRule: rule)
    }

    var isSpecial: Bool {
        category == EventCategory.birthdayID || category == EventCategory.anniversaryID
    }
}

struct WidgetSnapshot: Codable, Equatable {
    var lunar = true
    var festivals = true
    var badges = true
    var clock24 = true
    var records: [WidgetRecord]?

    static var file: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "CalendarAppGroup") as? String,
              group.hasPrefix("group.") else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("calendar-widget-v1.json")
    }

    static func read(from url: URL? = file) -> Self {
        guard let url, let data = try? Data(contentsOf: url),
              let result = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return result
    }

    func save(to url: URL) throws {
        let data = try JSONEncoder().encode(self)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var target = url
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try? target.setResourceValues(attributes)
    }

    func upcoming(at date: Date) -> [EventOccurrence] {
        let end = CalendarMath.add(.day, value: 7, to: CalendarMath.startOfDay(date))
        return (records ?? []).flatMap { $0.event.occurrences(from: date, to: end) }
            .sorted { a, b in
                if a.start != b.start { return a.start < b.start }
                return a.event.title < b.event.title
            }
    }

    // Include several future midnights even when WidgetKit postpones the next reload.
    func timeline(from now: Date, agenda: Bool) -> [Date] {
        let today = CalendarMath.startOfDay(now)
        let nights = (1...3).map { CalendarMath.add(.day, value: $0, to: today) }
        var points = Set([now] + nights)
        if agenda {
            let changes = upcoming(at: now).flatMap { [$0.start, $0.end] }
                .filter { $0 > now && $0 < nights[0] }.sorted()
            points.formUnion(changes.prefix(16))
        }
        return points.sorted()
    }

    static func demonstration(on date: Date) -> Self {
        let today = CalendarMath.startOfDay(date)
        func sample(_ title: String, _ days: Int, _ hour: Int, _ category: String) -> WidgetRecord {
            let day = CalendarMath.add(.day, value: days, to: today)
            let start = CalendarMath.add(.hour, value: hour, to: day)
            return WidgetRecord(CalendarEvent(title: title, start: start,
                end: start.addingTimeInterval(3600), categoryID: category))
        }
        return Self(records: [sample("设计评审会", 0, 10, "work"), sample("午后阅读", 0, 15, "life"),
                              sample("发布会", 0, 17, "work"), sample("和家人吃晚饭", 0, 19, "life"),
                              sample("妈妈的生日", 2, 9, "birthday"), sample("结婚纪念日", 18, 9, "anniversary"),
                              sample("毕业纪念日", 28, 9, "anniversary")])
    }
}

struct WidgetDestination: Equatable {
    enum Action: String { case day, month, add, settings }
    let action: Action
    let date: Date

    static func link(_ action: Action, _ date: Date) -> URL {
        URL(string: "miuicalendar://\(action.rawValue)/\(CalendarMath.dayKey(date))")!
    }

    init?(_ url: URL) {
        guard url.scheme == "miuicalendar", let host = url.host,
              let action = Action(rawValue: host), url.user == nil, url.port == nil,
              url.path.count == 9, let key = Int(url.lastPathComponent),
              (19000101...21001231).contains(key),
              let date = CalendarMath.date(year: key / 10000, month: key / 100 % 100, day: key % 100),
              CalendarMath.dayKey(date) == key else { return nil }
        self.action = action
        self.date = CalendarMath.startOfDay(date)
    }
}

struct WidgetDay {
    struct Milestone {
        let title: String
        let date: Date
        let days: Int
    }
    let date: Date
    let snapshot: WidgetSnapshot
    let day: DayCell
    let month: MonthContext
    let agenda: [EventOccurrence]
    let milestones: [Milestone]
    let totalToday: Int

    init(date: Date, snapshot: WidgetSnapshot, year: YearContext) {
        self.date = date
        self.snapshot = snapshot
        // Each timeline entry receives the context of its own year, including January 1.
        let cell = year.day(for: date)!
        day = cell
        month = year.month(cell.month)!
        let start = CalendarMath.startOfDay(date)
        let tomorrow = CalendarMath.add(.day, value: 1, to: start)
        let remaining = snapshot.upcoming(at: date)
        agenda = Array(remaining.prefix(4))
        totalToday = remaining.filter { $0.start < tomorrow }.count
        let personal = (snapshot.records ?? []).filter(\.isSpecial).compactMap { item -> Milestone? in
            let limit = max(item.start, start)
            let through = CalendarMath.add(.day, value: 370, to: limit)
            guard let next = item.event.occurrences(from: start, to: through).first else { return nil }
            return Milestone(title: item.title, date: next.start, days: max(0, CalendarMath.daysBetween(start, next.start)))
        }.sorted { $0.date < $1.date }
        var dates = year.festivals.filter { $0.countsInCountdown && $0.dayKey >= cell.dayKey }
        if dates.count < 3 {
            let next = year.year + 1
            dates += Festivals.solarAndTermOccurrences(for: next, terms: SolarTerms.terms(forChinaYear: next))
                .filter(\.countsInCountdown)
        }
        let holidays = dates.sorted {
            $0.dayKey == $1.dayKey ? $0.priority < $1.priority : $0.dayKey < $1.dayKey
        }.prefix(3).map { Milestone(title: $0.name, date: $0.date, days: CalendarMath.daysBetween(start, $0.date)) }
        milestones = Array((personal + holidays).prefix(3))
    }

    var lunar: String { snapshot.lunar ? day.lunarDayText : "" }
    var yearMonth: String { "\(day.year)/\(day.month)" }
    var weekday: String { CalendarMath.weekdayChineseShort(date) }
}
