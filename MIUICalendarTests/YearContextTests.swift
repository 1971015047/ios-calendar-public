import XCTest
@testable import MIUICalendar

final class YearContextTests: XCTestCase {
    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        CalendarMath.date(year: year, month: month, day: day)!
    }

    func testDecemberLabelsFollowMIUIPriority() {
        let context = YearContextBuilder.build(year: 2026, holidays: HolidayCalendar(data: nil))

        XCTAssertEqual(context.day(for: day(2026, 12, 19))?.lunarLabel, "十一")
        XCTAssertFalse(context.day(for: day(2026, 12, 19))!.labelIsSpecial)

        XCTAssertEqual(context.day(for: day(2026, 12, 20))?.lunarLabel, "澳门回归")
        XCTAssertTrue(context.day(for: day(2026, 12, 20))!.labelIsSpecial)

        XCTAssertEqual(context.day(for: day(2026, 12, 22))?.lunarLabel, "冬至")
        XCTAssertEqual(context.day(for: day(2026, 12, 22))?.solarTerm, "冬至")

        XCTAssertEqual(context.day(for: day(2026, 12, 24))?.lunarLabel, "平安夜")
        XCTAssertFalse(context.day(for: day(2026, 12, 24))!.labelIsSpecial)

        XCTAssertEqual(context.day(for: day(2026, 12, 25))?.lunarLabel, "圣诞节")
        XCTAssertEqual(context.day(for: day(2026, 12, 13))?.lunarLabel, "公祭日")
        XCTAssertEqual(context.day(for: day(2026, 12, 31))?.lunarLabel, "冬二九")
    }

    func testFestivalSettingIsIndependentFromLunarAndColor() throws {
        let context = YearContextBuilder.build(year: 2026, holidays: HolidayCalendar(data: nil))
        let eve = try XCTUnwrap(context.day(for: day(2026, 12, 24)))
        XCTAssertEqual(eve.gridLabel(showLunar: false, showFestivals: true), "平安夜")
        XCTAssertEqual(eve.gridLabel(showLunar: true, showFestivals: false), eve.lunar.dayName)
        XCTAssertNil(eve.gridLabel(showLunar: false, showFestivals: false))
        let ordinary = try XCTUnwrap(context.day(for: day(2026, 12, 19)))
        XCTAssertNil(ordinary.gridLabel(showLunar: false, showFestivals: true))
    }

    func testHolidayBadgesAreLoaded() {
        let json = """
        {
          "version": 1,
          "updated": "2026-12-20",
          "source": null,
          "note": null,
          "days": [
            {"date": "2026-01-01", "name": "元旦", "type": "off"},
            {"date": "2026-01-04", "name": "元旦调休", "type": "work"}
          ]
        }
        """
        let holidays = HolidayCalendar(data: Data(json.utf8))
        let context = YearContextBuilder.build(year: 2026, holidays: holidays)

        XCTAssertEqual(context.day(for: day(2026, 1, 1))?.badge, .rest)
        XCTAssertEqual(context.day(for: day(2026, 1, 4))?.badge, .work)
        XCTAssertNil(context.day(for: day(2026, 1, 2))?.badge)
    }

    func testMonthGridAndFestivals() {
        let context = YearContextBuilder.build(year: 2026, holidays: HolidayCalendar(data: nil))
        let december = context.month(12)!

        XCTAssertEqual(december.visibleRows, 5)
        XCTAssertEqual(december.weeks.count, 6)
        XCTAssertEqual(CalendarMath.mondayIndex(of: day(2026, 12, 1)), 1)
        XCTAssertEqual(december.weeks[0][0].day, 30)
        XCTAssertEqual(december.weeks[0][0].month, 11)

        XCTAssertTrue(context.festivals.contains { $0.name == "春节" && $0.dayKey == 20260217 })
        XCTAssertTrue(context.festivals.contains { $0.name == "冬至" && $0.dayKey == 20261222 })
        XCTAssertTrue(context.festivals.contains { $0.name == "澳门回归纪念日" && $0.dayKey == 20261220 })
    }
}
