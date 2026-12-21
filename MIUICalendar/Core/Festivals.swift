import Foundation

struct LunarKey: Hashable {
    let year: Int
    let month: Int
    let day: Int
    let isLeapMonth: Bool
}

enum FestivalKind: String, Hashable {
    case solar
    case lunar
    case term
    case observance
}

struct FestivalOccurrence: Identifiable, Hashable {
    let name: String
    let date: Date
    let dayKey: Int
    let kind: FestivalKind
    let isOfficial: Bool
    let isMajor: Bool
    let priority: Int
    let countsInCountdown: Bool

    var id: String { "\(dayKey)-\(name)" }
    var isSpecial: Bool { isOfficial || kind == .term }

    /// Compact label used inside month and week cells.
    var gridName: String {
        switch name {
        case "澳门回归纪念日": return "澳门回归"
        case "国家公祭日": return "公祭日"
        case "中国人民抗日战争胜利纪念日": return "抗战胜利日"
        case "长津湖胜利日": return "长津湖"
        case "消费者权益日": return "消费维权"
        default: return name
        }
    }
}

enum Festivals {
    private enum Rule {
        case solar(month: Int, day: Int)
        case lunar(month: Int, day: Int)
        case term(String)
        case nthWeekday(month: Int, weekday: Int, nth: Int)
        case lunarEve
    }

    private struct Definition {
        let name: String
        let rule: Rule
        let official: Bool
        let countdown: Bool
        let major: Bool

        init(name: String, rule: Rule, official: Bool, countdown: Bool, major: Bool = false) {
            self.name = name
            self.rule = rule
            self.official = official
            self.countdown = countdown
            self.major = major
        }
    }

    // Priority: official holiday 0, solar term 1, traditional observance 2.
    private static let definitions: [Definition] = [
        Definition(name: "元旦", rule: .solar(month: 1, day: 1), official: true, countdown: true, major: true),
        Definition(name: "春节", rule: .lunar(month: 1, day: 1), official: true, countdown: true, major: true),
        Definition(name: "元宵节", rule: .lunar(month: 1, day: 15), official: false, countdown: true),
        Definition(name: "龙抬头", rule: .lunar(month: 2, day: 2), official: false, countdown: true),
        Definition(name: "劳动节", rule: .solar(month: 5, day: 1), official: true, countdown: true, major: true),
        Definition(name: "端午节", rule: .lunar(month: 5, day: 5), official: true, countdown: true, major: true),
        Definition(name: "七夕", rule: .lunar(month: 7, day: 7), official: false, countdown: true),
        Definition(name: "中元节", rule: .lunar(month: 7, day: 15), official: false, countdown: true),
        Definition(name: "中秋节", rule: .lunar(month: 8, day: 15), official: true, countdown: true, major: true),
        Definition(name: "重阳节", rule: .lunar(month: 9, day: 9), official: false, countdown: true),
        Definition(name: "腊八节", rule: .lunar(month: 12, day: 8), official: false, countdown: true),
        Definition(name: "小年", rule: .lunar(month: 12, day: 23), official: false, countdown: true),
        Definition(name: "除夕", rule: .lunarEve, official: true, countdown: true, major: true),
        Definition(name: "国庆节", rule: .solar(month: 10, day: 1), official: true, countdown: true, major: true),
        Definition(name: "国家公祭日", rule: .solar(month: 12, day: 13), official: true, countdown: true),
        Definition(name: "澳门回归纪念日", rule: .solar(month: 12, day: 20), official: true, countdown: true),
        Definition(name: "长津湖胜利日", rule: .solar(month: 12, day: 24), official: true, countdown: true),
        Definition(name: "中国人民抗日战争胜利纪念日", rule: .solar(month: 9, day: 3), official: true, countdown: true),
        Definition(name: "烈士纪念日", rule: .solar(month: 9, day: 30), official: true, countdown: true),
        Definition(name: "情人节", rule: .solar(month: 2, day: 14), official: false, countdown: true),
        Definition(name: "妇女节", rule: .solar(month: 3, day: 8), official: false, countdown: true),
        Definition(name: "植树节", rule: .solar(month: 3, day: 12), official: false, countdown: true),
        Definition(name: "消费者权益日", rule: .solar(month: 3, day: 15), official: false, countdown: true),
        Definition(name: "愚人节", rule: .solar(month: 4, day: 1), official: false, countdown: true),
        Definition(name: "儿童节", rule: .solar(month: 6, day: 1), official: false, countdown: true),
        Definition(name: "教师节", rule: .solar(month: 9, day: 10), official: false, countdown: true),
        Definition(name: "万圣夜", rule: .solar(month: 10, day: 31), official: false, countdown: true),
        Definition(name: "平安夜", rule: .solar(month: 12, day: 24), official: false, countdown: true),
        Definition(name: "圣诞节", rule: .solar(month: 12, day: 25), official: false, countdown: true),
        Definition(name: "母亲节", rule: .nthWeekday(month: 5, weekday: 1, nth: 2), official: false, countdown: true),
        Definition(name: "父亲节", rule: .nthWeekday(month: 6, weekday: 1, nth: 3), official: false, countdown: true),
        Definition(name: "感恩节", rule: .nthWeekday(month: 11, weekday: 5, nth: 4), official: false, countdown: true)
    ]

    static func occurrences(
        for year: Int,
        lunarDates: [LunarKey: Date],
        terms: [SolarTerm]
    ) -> [FestivalOccurrence] {
        var result: [FestivalOccurrence] = []

        for definition in definitions {
            switch definition.rule {
            case let .solar(month, day):
                if let date = CalendarMath.date(year: year, month: month, day: day) {
                    append(
                        name: definition.name,
                        date: date,
                        kind: .solar,
                        official: definition.official,
                        major: definition.major,
                        countdown: definition.countdown,
                        to: &result
                    )
                }

            case let .lunar(month, day):
                for lunarYear in [year - 1, year, year + 1] {
                    let key = LunarKey(year: lunarYear, month: month, day: day, isLeapMonth: false)
                    guard let date = lunarDates[key],
                          CalendarMath.calendar.component(.year, from: date) == year else { continue }
                    append(
                        name: definition.name,
                        date: date,
                        kind: .lunar,
                        official: definition.official,
                        major: definition.major,
                        countdown: definition.countdown,
                        to: &result
                    )
                }

            case let .term(name):
                if let term = terms.first(where: { $0.name == name }) {
                    append(
                        name: name,
                        date: term.date,
                        kind: .term,
                        official: false,
                        major: false,
                        countdown: true,
                        to: &result
                    )
                }

            case let .nthWeekday(month, weekday, nth):
                if let date = nthWeekday(year: year, month: month, weekday: weekday, nth: nth) {
                    append(
                        name: definition.name,
                        date: date,
                        kind: .observance,
                        official: definition.official,
                        major: definition.major,
                        countdown: definition.countdown,
                        to: &result
                    )
                }

            case .lunarEve:
                for lunarYear in [year - 1] {
                    let eve = lunarEve(lunarYear: lunarYear, lunarDates: lunarDates)
                    guard let eve,
                          CalendarMath.calendar.component(.year, from: eve) == year else { continue }
                    append(
                        name: definition.name,
                        date: eve,
                        kind: .lunar,
                        official: true,
                        major: true,
                        countdown: true,
                        to: &result
                    )
                }
            }
        }

        for term in terms {
            append(
                name: term.name,
                date: term.date,
                kind: .term,
                official: false,
                major: false,
                countdown: true,
                to: &result
            )
        }

        var seen = Set<String>()
        let deduped = result
            .filter { seen.insert($0.id).inserted }
            .sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                if $0.priority != $1.priority { return $0.priority < $1.priority }
                return $0.name < $1.name
            }
        return deduped
    }

    /// Solar and solar-term festivals only. Used for faded adjacent-month days where
    /// the full lunar index for the neighbouring year is not available.
    static func solarAndTermOccurrences(for year: Int, terms: [SolarTerm]) -> [FestivalOccurrence] {
        var result: [FestivalOccurrence] = []
        for definition in definitions {
            switch definition.rule {
            case let .solar(month, day):
                if let date = CalendarMath.date(year: year, month: month, day: day) {
                    append(
                        name: definition.name,
                        date: date,
                        kind: .solar,
                        official: definition.official,
                        major: definition.major,
                        countdown: definition.countdown,
                        to: &result
                    )
                }
            case let .nthWeekday(month, weekday, nth):
                if let date = nthWeekday(year: year, month: month, weekday: weekday, nth: nth) {
                    append(
                        name: definition.name,
                        date: date,
                        kind: .observance,
                        official: definition.official,
                        major: definition.major,
                        countdown: definition.countdown,
                        to: &result
                    )
                }
            default:
                continue
            }
        }
        for term in terms {
            append(
                name: term.name,
                date: term.date,
                kind: .term,
                official: false,
                major: false,
                countdown: true,
                to: &result
            )
        }
        return result
    }

    private static func append(
        name: String,
        date: Date,
        kind: FestivalKind,
        official: Bool,
        major: Bool,
        countdown: Bool,
        to result: inout [FestivalOccurrence]
    ) {
        let priority = official ? 0 : (kind == .term ? 1 : 2)
        result.append(
            FestivalOccurrence(
                name: name,
                date: date,
                dayKey: CalendarMath.dayKey(date),
                kind: kind,
                isOfficial: official,
                isMajor: major,
                priority: priority,
                countsInCountdown: countdown
            )
        )
    }

    private static func nthWeekday(year: Int, month: Int, weekday: Int, nth: Int) -> Date? {
        guard let first = CalendarMath.date(year: year, month: month, day: 1) else { return nil }
        let firstWeekday = CalendarMath.calendar.component(.weekday, from: first)
        let offset = (weekday - firstWeekday + 7) % 7
        let day = 1 + offset + (nth - 1) * 7
        guard day <= CalendarMath.daysInMonth(first) else { return nil }
        return CalendarMath.date(year: year, month: month, day: day)
    }

    private static func lunarEve(lunarYear: Int, lunarDates: [LunarKey: Date]) -> Date? {
        let lastDays = lunarDates.keys
            .filter { $0.year == lunarYear && $0.month == 12 && !$0.isLeapMonth }
            .map(\.day)
        guard let lastDay = lastDays.max() else { return nil }
        return lunarDates[LunarKey(year: lunarYear, month: 12, day: lastDay, isLeapMonth: false)]
    }
}
