import XCTest
@testable import MIUICalendar

final class ICSTests: XCTestCase {
    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 9) -> Date {
        let base = CalendarMath.date(year: year, month: month, day: day)!
        return CalendarMath.calendar.date(bySettingHour: hour, minute: 30, second: 0, of: base) ?? base
    }

    func testTimedEventRoundTrip() {
        let start = day(2026, 12, 19)
        let event = CalendarEvent(
            title: "会议, 讨论",
            notes: "第一行\n第二行",
            location: "会议室;A",
            start: start,
            end: start.addingTimeInterval(5_400),
            reminderMinutes: 10,
            repeatRule: .weekly
        )

        let text = ICS.export(events: [event], categories: EventCategory.defaults)
        XCTAssertTrue(text.contains("BEGIN:VCALENDAR"))
        XCTAssertTrue(text.contains("BEGIN:VEVENT"))
        XCTAssertTrue(text.contains("RRULE:FREQ=WEEKLY"))

        let imported = ICS.parse(text)
        XCTAssertEqual(imported.count, 1)
        XCTAssertEqual(imported[0].title, "会议, 讨论")
        XCTAssertEqual(imported[0].notes, "第一行\n第二行")
        XCTAssertEqual(imported[0].location, "会议室;A")
        XCTAssertEqual(imported[0].repeatRule, .weekly)
        XCTAssertEqual(imported[0].reminderMinutes, 10)
    }

    func testAllDayEventRoundTrip() {
        let start = CalendarMath.startOfDay(day(2026, 12, 19))
        let event = CalendarEvent(
            title: "全天日程",
            isAllDay: true,
            start: start,
            end: CalendarMath.add(.day, value: 1, to: start)
        )

        let imported = ICS.parse(ICS.export(events: [event], categories: EventCategory.defaults))
        XCTAssertEqual(imported.count, 1)
        XCTAssertTrue(imported[0].isAllDay)
        XCTAssertEqual(CalendarMath.dayKey(imported[0].start), 20261219)
        XCTAssertEqual(CalendarMath.dayKey(imported[0].end), 20261220)
    }

    func testLongLinesAreFoldedAndUnfolded() {
        let start = day(2026, 12, 19)
        let longTitle = String(repeating: "很长标题", count: 20)
        let event = CalendarEvent(
            title: longTitle,
            start: start,
            end: start.addingTimeInterval(3_600)
        )

        let text = ICS.export(events: [event], categories: EventCategory.defaults)
        XCTAssertTrue(text.contains("\r\n "))
        XCTAssertEqual(ICS.parse(text).first?.title, longTitle)
    }
}
