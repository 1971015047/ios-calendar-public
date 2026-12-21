import Foundation

struct LunarDate: Hashable {
    let year: Int
    let month: Int
    let day: Int
    let isLeapMonth: Bool

    var monthName: String {
        let names = ["正月", "二月", "三月", "四月", "五月", "六月",
                     "七月", "八月", "九月", "十月", "冬月", "腊月"]
        let base = names[max(0, min(11, month - 1))]
        return isLeapMonth ? "闰" + base : base
    }

    var dayName: String {
        ChineseCalendar.dayName(day)
    }

    var isFirstDay: Bool { day == 1 }
}

enum ChineseCalendar {
    static let calendar: Calendar = {
        var value = Calendar(identifier: .chinese)
        value.locale = Locale(identifier: "zh_CN")
        value.timeZone = CalendarMath.chinaTimeZone
        return value
    }()

    static let stems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    static let branches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    static let zodiacs = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]

    private static let dayNames = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    private static var newYearCache: [Int: Date] = [:]
    private static let newYearLock = NSLock()

    static func dayName(_ day: Int) -> String {
        guard day >= 1, day <= dayNames.count else { return "\(day)" }
        return dayNames[day - 1]
    }

    /// Chinese lunar date for the Gregorian date the user is looking at.
    /// The Gregorian y/m/d is anchored at noon in China Standard Time so device time zones cannot shift the result.
    static func lunarDate(for date: Date) -> LunarDate {
        let local = CalendarMath.calendar.dateComponents([.year, .month, .day], from: date)
        return lunarComponents(
            chinaYear: local.year ?? 2000,
            chinaMonth: local.month ?? 1,
            chinaDay: local.day ?? 1
        )
    }

    static func lunarComponents(chinaYear: Int, chinaMonth: Int, chinaDay: Int) -> LunarDate {
        guard let anchor = CalendarMath.chinaCalendar.date(
            from: DateComponents(year: chinaYear, month: chinaMonth, day: chinaDay, hour: 12)
        ) else {
            return LunarDate(year: chinaYear, month: chinaMonth, day: chinaDay, isLeapMonth: false)
        }
        let components = calendar.dateComponents([.month, .day, .isLeapMonth], from: anchor)
        let lunarYear = lunarYearNumber(chinaYear: chinaYear, chinaMonth: chinaMonth, chinaDay: chinaDay)
        return LunarDate(
            year: lunarYear,
            month: components.month ?? 1,
            day: components.day ?? 1,
            isLeapMonth: components.isLeapMonth ?? false
        )
    }

    /// Foundation's Chinese calendar exposes the 60-year cycle position as `year`
    /// (for example 43 for 2026), not the Gregorian-aligned lunar year. Resolve the
    /// real lunar year by comparing the date with that Gregorian year's Chinese New Year.
    static func lunarYearNumber(chinaYear: Int, chinaMonth: Int, chinaDay: Int) -> Int {
        let key = CalendarMath.dayKey(year: chinaYear, month: chinaMonth, day: chinaDay)
        if let newYear = chineseNewYear(gregorianYear: chinaYear),
           key >= CalendarMath.dayKey(newYear) {
            return chinaYear
        }
        return chinaYear - 1
    }

    static func chineseNewYear(gregorianYear: Int) -> Date? {
        newYearLock.lock()
        if let cached = newYearCache[gregorianYear] {
            newYearLock.unlock()
            return cached
        }
        newYearLock.unlock()

        guard let start = CalendarMath.chinaCalendar.date(
            from: DateComponents(year: gregorianYear, month: 1, day: 10, hour: 12)
        ) else { return nil }

        var result: Date?
        for offset in 0..<50 {
            guard let candidate = CalendarMath.chinaCalendar.date(byAdding: .day, value: offset, to: start) else {
                continue
            }
            let components = calendar.dateComponents([.month, .day, .isLeapMonth], from: candidate)
            if components.month == 1, components.day == 1, components.isLeapMonth == false {
                let gregorian = CalendarMath.chinaCalendar.dateComponents([.year, .month, .day], from: candidate)
                if let year = gregorian.year, let month = gregorian.month, let day = gregorian.day {
                    result = CalendarMath.date(year: year, month: month, day: day)
                }
                break
            }
        }

        if let result {
            newYearLock.lock()
            newYearCache[gregorianYear] = result
            newYearLock.unlock()
        }
        return result
    }

    static func dateForLunar(year: Int, month: Int, day: Int, isLeap: Bool = false) -> Date? {
        guard let start = CalendarMath.chinaCalendar.date(
            from: DateComponents(year: year, month: 1, day: 1, hour: 12)
        ) else { return nil }

        for offset in 0..<430 {
            guard let candidate = CalendarMath.chinaCalendar.date(byAdding: .day, value: offset, to: start) else {
                continue
            }
            let china = CalendarMath.chinaCalendar.dateComponents([.year, .month, .day], from: candidate)
            guard let yearValue = china.year, let monthValue = china.month, let dayValue = china.day else { continue }
            let lunar = lunarComponents(chinaYear: yearValue, chinaMonth: monthValue, chinaDay: dayValue)
            if lunar.year == year, lunar.month == month, lunar.day == day, lunar.isLeapMonth == isLeap {
                return CalendarMath.date(year: yearValue, month: monthValue, day: dayValue)
            }
        }
        return nil
    }

    static func lunarNewYear(of lunarYear: Int) -> Date? {
        dateForLunar(year: lunarYear, month: 1, day: 1)
    }

    static func ganzhiYear(for lunarYear: Int) -> String {
        let index = positiveModulo(lunarYear - 4, 60)
        return stems[index % 10] + branches[index % 12]
    }

    static func zodiac(for lunarYear: Int) -> String {
        let index = positiveModulo(lunarYear - 4, 12)
        return zodiacs[index]
    }

    static func ganzhiDay(for date: Date) -> String {
        let components = CalendarMath.calendar.dateComponents([.year, .month, .day], from: date)
        let jdn = julianDayNumber(
            year: components.year ?? 2000,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
        let index = positiveModulo(jdn + 49, 60)
        return stems[index % 10] + branches[index % 12]
    }

    static func ganzhiMonth(for date: Date, jieTerms: [SolarTerm]) -> String {
        let key = CalendarMath.dayKey(date)
        guard let current = jieTerms.sorted(by: { $0.dayKey < $1.dayKey }).last(where: { $0.dayKey <= key }),
              let offset = SolarTerms.jieOffsets[current.name] else {
            return ""
        }

        let localYear = CalendarMath.calendar.component(.year, from: date)
        let liChunKey = SolarTerms.terms(forChinaYear: localYear)
            .first(where: { $0.name == "立春" })?.dayKey ?? 0
        let solarYear = key < liChunKey ? localYear - 1 : localYear
        let yearStem = positiveModulo(solarYear - 4, 10)
        let stem = (yearStem * 2 + 2 + offset) % 10
        let branch = (2 + offset) % 12
        return stems[stem] + branches[branch]
    }

    /// "冬二九" style labels on the first day of each nine-day period after the winter solstice.
    static func shujiuLabel(for date: Date, terms: [SolarTerm]) -> String? {
        let localYear = CalendarMath.calendar.component(.year, from: date)
        let month = CalendarMath.calendar.component(.month, from: date)
        let candidateYears = month >= 11 ? [localYear, localYear - 1] : [localYear - 1, localYear]

        for year in candidateYears {
            guard let solstice = terms.first(where: { $0.name == "冬至" && $0.dayKey / 10_000 == year })
                ?? SolarTerms.terms(forChinaYear: year).first(where: { $0.name == "冬至" }) else {
                continue
            }
            let days = CalendarMath.daysBetween(solstice.date, date)
            if days == 0 { return "一九" }
            if days > 0, days < 81, days % 9 == 0 {
                let index = days / 9 + 1
                let names = ["一", "二", "三", "四", "五", "六", "七", "八", "九"]
                return "冬" + names[min(8, index - 1)] + "九"
            }
        }
        return nil
    }

    static func positiveModulo(_ value: Int, _ divisor: Int) -> Int {
        let result = value % divisor
        return result >= 0 ? result : result + divisor
    }

    private static func julianDayNumber(year: Int, month: Int, day: Int) -> Int {
        let a = (14 - month) / 12
        let y = year + 4800 - a
        let m = month + 12 * a - 3
        return day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
    }
}
