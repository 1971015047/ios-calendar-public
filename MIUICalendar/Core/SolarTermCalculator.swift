import Foundation

struct SolarTerm: Hashable, Identifiable {
    let name: String
    let longitude: Double
    let date: Date
    let dayKey: Int

    var id: Int { dayKey }
}

/// Solar terms are calculated from the sun's apparent ecliptic longitude.
/// Accuracy is within a couple of minutes, which is enough to place every term on the correct day.
enum SolarTerms {
    struct Definition {
        let name: String
        let longitude: Double
        let month: Int
        let day: Int
    }

    static let definitions: [Definition] = [
        Definition(name: "小寒", longitude: 285, month: 1, day: 5),
        Definition(name: "大寒", longitude: 300, month: 1, day: 20),
        Definition(name: "立春", longitude: 315, month: 2, day: 4),
        Definition(name: "雨水", longitude: 330, month: 2, day: 19),
        Definition(name: "惊蛰", longitude: 345, month: 3, day: 5),
        Definition(name: "春分", longitude: 0, month: 3, day: 20),
        Definition(name: "清明", longitude: 15, month: 4, day: 5),
        Definition(name: "谷雨", longitude: 30, month: 4, day: 20),
        Definition(name: "立夏", longitude: 45, month: 5, day: 5),
        Definition(name: "小满", longitude: 60, month: 5, day: 21),
        Definition(name: "芒种", longitude: 75, month: 6, day: 5),
        Definition(name: "夏至", longitude: 90, month: 6, day: 21),
        Definition(name: "小暑", longitude: 105, month: 7, day: 7),
        Definition(name: "大暑", longitude: 120, month: 7, day: 23),
        Definition(name: "立秋", longitude: 135, month: 8, day: 7),
        Definition(name: "处暑", longitude: 150, month: 8, day: 23),
        Definition(name: "白露", longitude: 165, month: 9, day: 7),
        Definition(name: "秋分", longitude: 180, month: 9, day: 23),
        Definition(name: "寒露", longitude: 195, month: 10, day: 8),
        Definition(name: "霜降", longitude: 210, month: 10, day: 23),
        Definition(name: "立冬", longitude: 225, month: 11, day: 7),
        Definition(name: "小雪", longitude: 240, month: 11, day: 22),
        Definition(name: "大雪", longitude: 255, month: 12, day: 7),
        Definition(name: "冬至", longitude: 270, month: 12, day: 22)
    ]

    /// Month branch offset from 寅 = 0; used by the sexagenary month calculation.
    static let jieOffsets: [String: Int] = [
        "立春": 0, "惊蛰": 1, "清明": 2, "立夏": 3, "芒种": 4, "小暑": 5,
        "立秋": 6, "白露": 7, "寒露": 8, "立冬": 9, "大雪": 10, "小寒": 11
    ]

    private static var cache: [Int: [SolarTerm]] = [:]
    private static let cacheLock = NSLock()

    static func terms(forChinaYear year: Int) -> [SolarTerm] {
        cacheLock.lock()
        if let cached = cache[year] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let computed = computeTerms(forChinaYear: year)
        cacheLock.lock()
        cache[year] = computed
        cacheLock.unlock()
        return computed
    }

    static func term(on date: Date) -> SolarTerm? {
        let key = CalendarMath.dayKey(date)
        let year = CalendarMath.calendar.component(.year, from: date)
        return terms(forChinaYear: year).first { $0.dayKey == key }
    }

    static func jieTerms(forChinaYear year: Int) -> [SolarTerm] {
        terms(forChinaYear: year).filter { jieOffsets[$0.name] != nil }
    }

    private static func computeTerms(forChinaYear year: Int) -> [SolarTerm] {
        var result: [SolarTerm] = []
        for definition in definitions {
            guard let nominal = CalendarMath.chinaCalendar.date(
                from: DateComponents(year: year, month: definition.month, day: definition.day, hour: 12)
            ) else { continue }

            let guess = julianDay(from: nominal)
            let solved = solve(targetLongitude: definition.longitude, near: guess)
            let instant = Date(timeIntervalSince1970: (solved - 2_440_587.5) * 86_400)
            let china = CalendarMath.chinaCalendar.dateComponents([.year, .month, .day], from: instant)
            guard let termYear = china.year,
                  let month = china.month,
                  let day = china.day,
                  termYear == year,
                  let localDate = CalendarMath.date(year: termYear, month: month, day: day) else {
                continue
            }

            result.append(
                SolarTerm(
                    name: definition.name,
                    longitude: definition.longitude,
                    date: localDate,
                    dayKey: CalendarMath.dayKey(year: termYear, month: month, day: day)
                )
            )
        }
        return result.sorted { $0.date < $1.date }
    }

    private static func julianDay(from date: Date) -> Double {
        date.timeIntervalSince1970 / 86_400.0 + 2_440_587.5
    }

    private static func solve(targetLongitude: Double, near julianDay: Double) -> Double {
        var low = julianDay - 4
        var high = julianDay + 4
        for _ in 0..<50 {
            let middle = (low + high) / 2
            let difference = delta(longitude: apparentSolarLongitude(julianDay: middle), target: targetLongitude)
            if difference < 0 {
                low = middle
            } else {
                high = middle
            }
        }
        return (low + high) / 2
    }

    private static func delta(longitude: Double, target: Double) -> Double {
        normalized(longitude - target + 180) - 180
    }

    private static func normalized(_ value: Double) -> Double {
        let remainder = value.truncatingRemainder(dividingBy: 360)
        return remainder < 0 ? remainder + 360 : remainder
    }

    /// Meeus low-precision apparent solar longitude, accurate to about 0.01 degrees.
    private static func apparentSolarLongitude(julianDay: Double) -> Double {
        let t = (julianDay - 2_451_545.0) / 36_525.0
        let meanLongitude = 280.46646 + 36_000.76983 * t + 0.0003032 * t * t
        let meanAnomaly = (357.52911 + 35_999.05029 * t - 0.0001537 * t * t) * .pi / 180
        let center = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(meanAnomaly)
            + (0.019993 - 0.000101 * t) * sin(2 * meanAnomaly)
            + 0.000289 * sin(3 * meanAnomaly)
        let trueLongitude = meanLongitude + center
        let omega = (125.04 - 1934.136 * t) * .pi / 180
        let apparent = trueLongitude - 0.00569 - 0.00478 * sin(omega)
        return normalized(apparent)
    }
}
