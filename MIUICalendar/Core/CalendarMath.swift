import Foundation

/// Shared Gregorian calendar helpers. The app follows MIUI Calendar's Monday-first week.
enum CalendarMath {
    static let chinaTimeZone: TimeZone = TimeZone(identifier: "Asia/Shanghai")
        ?? TimeZone(secondsFromGMT: 8 * 3600)!

    static let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "zh_CN")
        value.timeZone = .current
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 4
        return value
    }()

    static let chinaCalendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "zh_CN")
        value.timeZone = chinaTimeZone
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 4
        return value
    }()

    static let weekdaySymbols = ["一", "二", "三", "四", "五", "六", "日"]
    static let weekdayNames = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]

    static var today: Date { calendar.startOfDay(for: Date()) }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func add(_ component: Calendar.Component, value: Int, to date: Date) -> Date {
        calendar.date(byAdding: component, value: value, to: date) ?? date
    }

    static func daysBetween(_ start: Date, _ end: Date) -> Int {
        let from = calendar.startOfDay(for: start)
        let to = calendar.startOfDay(for: end)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    /// Monday-based index: Monday = 0 ... Sunday = 6.
    static func mondayIndex(of date: Date) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    static func dayKey(_ date: Date) -> Int {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return dayKey(
            year: components.year ?? 0,
            month: components.month ?? 0,
            day: components.day ?? 0
        )
    }

    static func dayKey(year: Int, month: Int, day: Int) -> Int {
        year * 10_000 + month * 100 + day
    }

    static func dayKey(from string: String) -> Int? {
        let parts = string.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else { return nil }
        return dayKey(year: year, month: month, day: day)
    }

    static func date(year: Int, month: Int, day: Int) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    static func monthStart(_ date: Date) -> Date {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: 1, hour: 12))
            ?? startOfDay(date)
    }

    static func weekStart(_ date: Date) -> Date {
        add(.day, value: -mondayIndex(of: date), to: startOfDay(date))
    }

    static func weekDates(_ date: Date) -> [Date] {
        let start = weekStart(date)
        return (0..<7).map { add(.day, value: $0, to: start) }
    }

    static func daysInMonth(_ date: Date) -> Int {
        calendar.range(of: .day, in: .month, for: date)?.count ?? 30
    }

    static func monthGrid(month: Date, rows: Int = 6) -> [Date] {
        let first = monthStart(month)
        let start = add(.day, value: -mondayIndex(of: first), to: first)
        return (0..<(rows * 7)).map { add(.day, value: $0, to: start) }
    }

    static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, inSameDayAs: rhs)
    }

    static func isSameMonth(_ lhs: Date, _ rhs: Date) -> Bool {
        let a = calendar.dateComponents([.year, .month], from: lhs)
        let b = calendar.dateComponents([.year, .month], from: rhs)
        return a.year == b.year && a.month == b.month
    }

    static func weekNumber(_ date: Date) -> Int {
        calendar.component(.weekOfYear, from: date)
    }

    static func weekdayName(_ date: Date) -> String {
        let index = calendar.component(.weekday, from: date) - 1
        return weekdayNames[max(0, min(6, index))]
    }

    static func weekdayShortName(_ date: Date) -> String {
        let index = mondayIndex(of: date)
        return weekdaySymbols[max(0, min(6, index))]
    }

    static func weekdayChineseShort(_ date: Date) -> String {
        let index = calendar.component(.weekday, from: date) - 1
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return names[max(0, min(6, index))]
    }

    static func monthTitle(_ date: Date) -> String {
        "\(calendar.component(.month, from: date))月"
    }

    static func timeText(_ date: Date, use24Hour: Bool) -> String {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        if use24Hour {
            return String(format: "%02d:%02d", hour, minute)
        }
        let suffix = hour < 12 ? "上午" : "下午"
        let displayHour = hour % 12 == 0 ? 12 : hour % 12
        return "\(suffix) \(displayHour):" + String(format: "%02d", minute)
    }

    static func dateText(_ date: Date) -> String {
        let components = calendar.dateComponents([.month, .day], from: date)
        return "\(components.month ?? 1)月\(components.day ?? 1)日"
    }

    static func fullDateText(_ date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d年%02d月%02d日",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    static func relativeDayText(_ days: Int) -> String {
        switch days {
        case 0: return "今天"
        case 1: return "明天"
        case 2: return "后天"
        default: return "\(days)天"
        }
    }
}
