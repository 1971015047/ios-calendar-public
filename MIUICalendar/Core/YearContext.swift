import Foundation

struct DayCell: Identifiable, Hashable {
    let date: Date
    let year: Int
    let month: Int
    let day: Int
    let dayKey: Int
    let weekday: Int
    let lunar: LunarDate
    let lunarLabel: String
    let labelIsSpecial: Bool
    let solarTerm: String?
    let festivals: [FestivalOccurrence]
    let badge: HolidayBadge?
    let isWeekend: Bool
    let numberIsSpecial: Bool
    let ganzhiYear: String
    let ganzhiMonth: String
    let ganzhiDay: String

    var id: Int { dayKey }
    var isToday: Bool { CalendarMath.isSameDay(date, Date()) }
    var lunarDayText: String { lunar.monthName + lunar.dayName }

    func gridLabel(showLunar: Bool, showFestivals: Bool) -> String? {
        let regular = lunar.day == 1 ? lunar.monthName : lunar.dayName
        if showFestivals && lunarLabel != regular { return lunarLabel }
        return showLunar ? regular : nil
    }
}

struct MonthContext: Identifiable {
    let month: Int
    let weeks: [[DayCell]]
    let visibleRows: Int

    var id: Int { month }
}

struct YearContext {
    let year: Int
    let ganzhiYear: String
    let zodiac: String
    let months: [MonthContext]
    let festivals: [FestivalOccurrence]
    let terms: [SolarTerm]

    private let dayMap: [Int: DayCell]

    func day(for date: Date) -> DayCell? {
        dayMap[CalendarMath.dayKey(date)]
    }

    func month(_ month: Int) -> MonthContext? {
        months.first { $0.month == month }
    }

    init(
        year: Int,
        ganzhiYear: String,
        zodiac: String,
        months: [MonthContext],
        festivals: [FestivalOccurrence],
        terms: [SolarTerm],
        dayMap: [Int: DayCell]
    ) {
        self.year = year
        self.ganzhiYear = ganzhiYear
        self.zodiac = zodiac
        self.months = months
        self.festivals = festivals
        self.terms = terms
        self.dayMap = dayMap
    }
}

enum YearContextBuilder {
    static func build(year: Int, holidays: HolidayCalendar = .shared) -> YearContext {
        let cellStart = CalendarMath.date(year: year - 1, month: 11, day: 20) ?? Date()
        let cellEnd = CalendarMath.date(year: year + 1, month: 3, day: 15) ?? Date()
        let lunarScanEnd = cellEnd

        let termsPrevious = SolarTerms.terms(forChinaYear: year - 1)
        let termsCurrent = SolarTerms.terms(forChinaYear: year)
        let termsNext = SolarTerms.terms(forChinaYear: year + 1)
        let termsByYear: [Int: [SolarTerm]] = [
            year - 1: termsPrevious,
            year: termsCurrent,
            year + 1: termsNext
        ]
        let allJieTerms = (termsPrevious + termsCurrent + termsNext)
            .filter { SolarTerms.jieOffsets[$0.name] != nil }

        var lunarIndex: [LunarKey: Date] = [:]
        var cursor = cellStart
        while cursor <= lunarScanEnd {
            let lunar = ChineseCalendar.lunarDate(for: cursor)
            let key = LunarKey(
                year: lunar.year,
                month: lunar.month,
                day: lunar.day,
                isLeapMonth: lunar.isLeapMonth
            )
            if lunarIndex[key] == nil {
                lunarIndex[key] = cursor
            }
            cursor = CalendarMath.add(.day, value: 1, to: cursor)
        }

        let festivals = Festivals.occurrences(
            for: year,
            lunarDates: lunarIndex,
            terms: termsCurrent
        )
        let adjacentFestivals = Festivals.solarAndTermOccurrences(for: year - 1, terms: termsPrevious)
            + Festivals.solarAndTermOccurrences(for: year + 1, terms: termsNext)
        let allFestivals = festivals + adjacentFestivals
        let festivalsByDay = Dictionary(grouping: allFestivals, by: \.dayKey)

        var dayMap: [Int: DayCell] = [:]
        cursor = cellStart
        while cursor <= cellEnd {
            let cell = makeCell(
                date: cursor,
                termsByYear: termsByYear,
                jieTerms: allJieTerms,
                festivalsByDay: festivalsByDay,
                holidays: holidays
            )
            dayMap[cell.dayKey] = cell
            cursor = CalendarMath.add(.day, value: 1, to: cursor)
        }

        var months: [MonthContext] = []
        for month in 1...12 {
            guard let first = CalendarMath.date(year: year, month: month, day: 1) else { continue }
            let leading = CalendarMath.mondayIndex(of: first)
            let dayCount = CalendarMath.daysInMonth(first)
            let visibleRows = max(4, min(6, (leading + dayCount + 6) / 7))

            var weeks: [[DayCell]] = []
            for week in 0..<6 {
                var row: [DayCell] = []
                for weekday in 0..<7 {
                    let offset = week * 7 + weekday - leading
                    let date = CalendarMath.add(.day, value: offset, to: first)
                    if let cell = dayMap[CalendarMath.dayKey(date)] {
                        row.append(cell)
                    }
                }
                if row.count == 7 {
                    weeks.append(row)
                }
            }
            if weeks.count < 6 {
                while weeks.count < 6 {
                    weeks.append(weeks.last ?? [])
                }
            }

            months.append(
                MonthContext(month: month, weeks: Array(weeks.prefix(6)), visibleRows: visibleRows)
            )
        }

        return YearContext(
            year: year,
            ganzhiYear: ChineseCalendar.ganzhiYear(for: year),
            zodiac: ChineseCalendar.zodiac(for: year),
            months: months,
            festivals: festivals,
            terms: termsCurrent,
            dayMap: dayMap
        )
    }

    private static func makeCell(
        date: Date,
        termsByYear: [Int: [SolarTerm]],
        jieTerms: [SolarTerm],
        festivalsByDay: [Int: [FestivalOccurrence]],
        holidays: HolidayCalendar
    ) -> DayCell {
        let parts = CalendarMath.calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        let localYear = parts.year ?? 2000
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        let key = CalendarMath.dayKey(year: localYear, month: month, day: day)
        let weekday = parts.weekday ?? 1
        let lunar = ChineseCalendar.lunarDate(for: date)
        let term = termsByYear[localYear]?.first { $0.dayKey == key }
        let dayFestivals = (festivalsByDay[key] ?? [])
            .sorted {
                if $0.priority != $1.priority { return $0.priority < $1.priority }
                return $0.name < $1.name
            }

        let major = dayFestivals.first { $0.isMajor }
        let traditional = dayFestivals.first { !$0.isOfficial && $0.kind != .term }
        let memorial = dayFestivals.first { $0.isOfficial && !$0.isMajor }
        let shujiu = ChineseCalendar.shujiuLabel(for: date, terms: termsByYear[localYear] ?? [])

        let label: String
        let labelIsSpecial: Bool
        if let term {
            label = term.name
            labelIsSpecial = true
        } else if let major {
            label = major.gridName
            labelIsSpecial = true
        } else if let traditional {
            label = traditional.gridName
            labelIsSpecial = false
        } else if let memorial {
            label = memorial.gridName
            labelIsSpecial = true
        } else if let shujiu {
            label = shujiu
            labelIsSpecial = false
        } else if lunar.day == 1 {
            label = lunar.monthName
            labelIsSpecial = false
        } else {
            label = lunar.dayName
            labelIsSpecial = false
        }

        let isWeekend = weekday == 1 || weekday == 7
        let numberIsSpecial = isWeekend || labelIsSpecial

        return DayCell(
            date: date,
            year: localYear,
            month: month,
            day: day,
            dayKey: key,
            weekday: weekday,
            lunar: lunar,
            lunarLabel: label,
            labelIsSpecial: labelIsSpecial,
            solarTerm: term?.name,
            festivals: dayFestivals,
            badge: holidays.badge(for: date),
            isWeekend: isWeekend,
            numberIsSpecial: numberIsSpecial,
            ganzhiYear: ChineseCalendar.ganzhiYear(for: lunar.year),
            ganzhiMonth: ChineseCalendar.ganzhiMonth(for: date, jieTerms: jieTerms),
            ganzhiDay: ChineseCalendar.ganzhiDay(for: date)
        )
    }
}
