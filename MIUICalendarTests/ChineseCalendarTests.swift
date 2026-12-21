import XCTest
@testable import MIUICalendar

final class ChineseCalendarTests: XCTestCase {
    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        CalendarMath.date(year: year, month: month, day: day)!
    }

    func testScreenshotDateMatchesLunarAndGanzhi() {
        let date = day(2026, 12, 19)
        let lunar = ChineseCalendar.lunarDate(for: date)

        XCTAssertEqual(lunar.year, 2026)
        XCTAssertEqual(lunar.month, 11)
        XCTAssertEqual(lunar.day, 11)
        XCTAssertFalse(lunar.isLeapMonth)
        XCTAssertEqual(lunar.monthName, "冬月")
        XCTAssertEqual(lunar.dayName, "十一")

        XCTAssertEqual(ChineseCalendar.ganzhiYear(for: 2026), "丙午")
        XCTAssertEqual(ChineseCalendar.zodiac(for: 2026), "马")
        XCTAssertEqual(ChineseCalendar.ganzhiDay(for: date), "丁卯")

        let jieTerms = SolarTerms.terms(forChinaYear: 2025)
            + SolarTerms.terms(forChinaYear: 2026)
        XCTAssertEqual(ChineseCalendar.ganzhiMonth(for: date, jieTerms: jieTerms), "庚子")
    }

    func testKnownLunarFestivalDates() {
        let springFestival = day(2026, 2, 17)
        let lunarNewYear = ChineseCalendar.lunarDate(for: springFestival)
        XCTAssertEqual(lunarNewYear.month, 1)
        XCTAssertEqual(lunarNewYear.day, 1)
        XCTAssertFalse(lunarNewYear.isLeapMonth)

        let midAutumn = day(2026, 9, 25)
        let lunarMidAutumn = ChineseCalendar.lunarDate(for: midAutumn)
        XCTAssertEqual(lunarMidAutumn.month, 8)
        XCTAssertEqual(lunarMidAutumn.day, 15)
    }

    func testLeapMonthResolution() {
        let leap = ChineseCalendar.lunarDate(for: day(2025, 7, 25))
        XCTAssertEqual(leap.year, 2025)
        XCTAssertEqual(leap.month, 6)
        XCTAssertEqual(leap.day, 1)
        XCTAssertTrue(leap.isLeapMonth)
        XCTAssertEqual(leap.monthName, "闰六月")
    }

    func testSolarTermDates() {
        let terms2026 = SolarTerms.terms(forChinaYear: 2026)
        XCTAssertEqual(terms2026.first { $0.name == "立春" }?.dayKey, 20260204)
        XCTAssertEqual(terms2026.first { $0.name == "清明" }?.dayKey, 20260405)
        XCTAssertEqual(terms2026.first { $0.name == "冬至" }?.dayKey, 20261222)

        let terms2025 = SolarTerms.terms(forChinaYear: 2025)
        XCTAssertEqual(terms2025.first { $0.name == "冬至" }?.dayKey, 20251221)
    }

    func testLunarDateLookup() {
        XCTAssertEqual(
            CalendarMath.dayKey(ChineseCalendar.dateForLunar(year: 2026, month: 11, day: 11)!),
            20261219
        )
        XCTAssertEqual(CalendarMath.dayKey(ChineseCalendar.lunarNewYear(of: 2026)!), 20260217)
        XCTAssertEqual(CalendarMath.dayKey(ChineseCalendar.chineseNewYear(gregorianYear: 2026)!), 20260217)
    }
}
