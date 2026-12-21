import XCTest
import UserNotifications
@testable import MIUICalendar

@MainActor
final class EventStoreTests: XCTestCase {
    private func makeTemporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("MIUICalendarTests-\(UUID().uuidString).json")
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 9) -> Date {
        let base = CalendarMath.date(year: year, month: month, day: day)!
        return CalendarMath.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: base) ?? base
    }

    func testMidnightAdvancesTodayWithoutMovingAnExplicitSelection() {
        let model = CalendarViewModel(now: day(2026, 12, 31))
        model.refreshToday(now: day(2027, 1, 1))
        XCTAssertEqual(model.selectedDayKey, 20270101)
        XCTAssertEqual(model.displayedYear, 2027)
        model.select(day(2026, 12, 19))
        model.refreshToday(now: day(2027, 1, 2))
        XCTAssertEqual(model.selectedDayKey, 20261219)
        XCTAssertEqual(CalendarMath.dayKey(model.today), 20270102)
    }

    func testPersistenceRoundTrip() {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = EventStore(fileURL: url)
        let start = day(2026, 12, 19)
        store.add(CalendarEvent(title: "测试日程", start: start, end: start.addingTimeInterval(3_600)))

        let reloaded = EventStore(fileURL: url)
        XCTAssertEqual(reloaded.events.count, 1)
        XCTAssertEqual(reloaded.events.first?.title, "测试日程")
    }

    func testDailyRepeatProducesOccurrence() {
        let start = day(2026, 12, 19)
        let event = CalendarEvent(
            title: "每日",
            start: start,
            end: start.addingTimeInterval(3_600),
            repeatRule: .daily
        )

        let rangeStart = CalendarMath.startOfDay(day(2026, 12, 21, hour: 0))
        let rangeEnd = CalendarMath.add(.day, value: 1, to: rangeStart)
        let occurrences = event.occurrences(from: rangeStart, to: rangeEnd)

        XCTAssertEqual(occurrences.count, 1)
        XCTAssertEqual(CalendarMath.dayKey(occurrences[0].start), 20261221)
    }

    func testAllDayEventOccursOnItsDay() {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let start = CalendarMath.startOfDay(day(2026, 12, 19))
        let event = CalendarEvent(
            title: "全天",
            isAllDay: true,
            start: start,
            end: CalendarMath.add(.day, value: 1, to: start)
        )
        let store = EventStore(fileURL: url)
        store.add(event)

        XCTAssertEqual(store.occurrences(on: start).count, 1)
        XCTAssertTrue(store.hasEvents(on: start))
    }

    func testHiddenCategoryIsExcluded() {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = EventStore(fileURL: url)
        let start = day(2026, 12, 19)
        store.add(
            CalendarEvent(
                title: "生活日程",
                start: start,
                end: start.addingTimeInterval(3_600),
                categoryID: EventCategory.lifeID
            )
        )

        XCTAssertEqual(store.occurrences(on: start).count, 1)
        store.toggleVisibility(id: EventCategory.lifeID)
        XCTAssertEqual(store.occurrences(on: start).count, 0)
        store.toggleVisibility(id: EventCategory.lifeID)
        XCTAssertEqual(store.occurrences(on: start).count, 1)
    }

    func testDeleteAndDeleteAll() {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = EventStore(fileURL: url)
        let start = day(2026, 12, 19)
        let first = CalendarEvent(title: "A", start: start, end: start.addingTimeInterval(600))
        let second = CalendarEvent(title: "B", start: start, end: start.addingTimeInterval(600))
        store.add(first)
        store.add(second)

        store.delete(id: first.id)
        XCTAssertEqual(store.events.count, 1)
        store.deleteAll()
        XCTAssertTrue(store.events.isEmpty)
    }

    func testUnreadableFileBlocksWritesAndPreservesRemindersUntilRetry() throws {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let original = Data("{bad JSON".utf8)
        try original.write(to: url)
        let store = EventStore(fileURL: url)
        let event = CalendarEvent.new(on: day(2026, 12, 19))
        XCTAssertNotNil(store.loadFailure)
        XCTAssertNil(store.reminderEvents)
        XCTAssertFalse(store.add(event))
        XCTAssertFalse(store.deleteAll())
        XCTAssertFalse(store.toggleVisibility(id: EventCategory.lifeID))
        XCTAssertNil(store.importEvents([event]))
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(try Data(contentsOf: url), original)

        try Data(#"{"version":1,"events":[],"categories":[]}"#.utf8).write(to: url)
        store.retryLoad()
        XCTAssertNil(store.loadFailure)
        XCTAssertTrue(store.add(event))
        XCTAssertEqual(EventStore(fileURL: url).events.first?.id, event.id)
    }

    func testUnknownFileVersionRemainsUntouched() throws {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let newer = Data(#"{"version":9,"events":[],"categories":[],"more":1}"#.utf8)
        try newer.write(to: url)
        let store = EventStore(fileURL: url)
        XCTAssertFalse(store.deleteAll())
        XCTAssertNotNil(store.loadFailure)
        XCTAssertEqual(try Data(contentsOf: url), newer)
    }

    func testFailedWriteKeepsLastCommittedState() throws {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = EventStore(fileURL: url)
        let event = CalendarEvent.new(on: day(2026, 12, 19))
        XCTAssertTrue(store.add(event))
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        XCTAssertFalse(store.delete(id: event.id))
        XCTAssertFalse(store.toggleVisibility(id: event.categoryID))
        XCTAssertEqual(store.visibleEvents.first?.id, event.id)
        XCTAssertNotNil(store.lastError)
    }

    func testImportDeduplicatesLocalExportAndIncomingBatch() {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = EventStore(fileURL: url)
        let first = CalendarEvent.new(on: day(2026, 12, 19))
        let second = CalendarEvent.new(on: day(2026, 12, 20))
        XCTAssertTrue(store.add(first))
        let batch = ICS.parse(ICS.export(events: [first, second, second], categories: store.categories))
        XCTAssertEqual(store.importEvents(batch), 1)
        XCTAssertEqual(EventStore(fileURL: url).importEvents(batch), 0)
        XCTAssertEqual(store.events.count, 2)
    }

    func testHiddenCategoryStopsAndRestoresReminders() throws {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = EventStore(fileURL: url)
        let now = day(2026, 12, 19, hour: 8)
        let event = CalendarEvent.new(on: now)
        XCTAssertTrue(store.add(event))
        let before = ReminderScheduler.plan(events: try XCTUnwrap(store.reminderEvents), now: now)
        XCTAssertEqual(before.first?.trigger, event.start.addingTimeInterval(-600))
        XCTAssertTrue(store.toggleVisibility(id: event.categoryID))
        XCTAssertEqual(store.reminderEvents, [])
        XCTAssertTrue(store.toggleVisibility(id: event.categoryID))
        let after = ReminderScheduler.plan(events: try XCTUnwrap(store.reminderEvents), now: now)
        XCTAssertEqual(before.map(\.identifier), after.map(\.identifier))
    }

    func testReminderWindowUsesTriggerDateAndCapsAtSixty() {
        let now = day(2026, 12, 19, hour: 8)
        let boundary = CalendarMath.add(.day, value: 60, to: now)
        let near = CalendarEvent(start: boundary, end: boundary.addingTimeInterval(600), reminderMinutes: 5)
        let plan = ReminderScheduler.plan(events: [near], now: now)
        XCTAssertEqual(plan.first?.trigger, boundary.addingTimeInterval(-300))
        let events = (1...65).map { offset -> CalendarEvent in
            let start = now.addingTimeInterval(Double(offset) * 60)
            return CalendarEvent(start: start, end: start.addingTimeInterval(60), reminderMinutes: 0)
        }
        let earliest = ReminderScheduler.plan(events: Array(events.reversed()), now: now)
        XCTAssertEqual(earliest.count, 60)
        XCTAssertEqual(earliest.last?.trigger, now.addingTimeInterval(3600))
    }

    func testAllDayReminderUsesNineAndDoesNotCreateTimedBlocks() {
        let now = day(2026, 12, 19, hour: 8)
        let start = CalendarMath.startOfDay(now)
        let end = CalendarMath.add(.day, value: 1, to: start)
        let event = CalendarEvent(isAllDay: true, start: start, end: end, reminderMinutes: 0)
        let plan = ReminderScheduler.plan(events: [event], now: now)
        XCTAssertEqual(plan.first?.trigger, day(2026, 12, 19))
        XCTAssertTrue(plan.first?.occurrence.timedSegments(in: [start]).isEmpty == true)
    }

    func testLegacyEventsNeverOptIntoAlarmsAndNewModesPersist() throws {
        let url = makeTemporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        var event = CalendarEvent.new(on: day(2026, 12, 21))
        let store = EventStore(fileURL: url)
        XCTAssertTrue(store.add(event))
        XCTAssertFalse(try String(contentsOf: url, encoding: .utf8).contains("\"delivery\""))
        XCTAssertEqual(EventStore(fileURL: url).event(id: event.id)?.reminderMode, .notification)
        for mode in [ReminderMode.alarm, .both, .notification] {
            event.reminderMode = mode
            XCTAssertTrue(store.update(event))
            XCTAssertEqual(EventStore(fileURL: url).event(id: event.id)?.reminderMode, mode)
        }
    }

    func testDifferentQueuesAndNoReminder() {
        let now = day(2026, 12, 19)
        var event = CalendarEvent.new(on: day(2026, 12, 20))
        for mode in ReminderMode.allCases {
            event.reminderMode = mode
            let channels = ReminderScheduler.channels(events: [event], now: now)
            XCTAssertEqual(channels.notifications.count, mode.usesNotification ? 1 : 0)
            XCTAssertEqual(channels.alarms.count, mode.usesAlarm ? 1 : 0)
        }
        event.reminderMinutes = nil
        XCTAssertTrue(ReminderScheduler.plan(events: [event], now: now).isEmpty)
        let full = (1...65).map { minutes in
            let start = now.addingTimeInterval(Double(minutes) * 60)
            return CalendarEvent(start: start, end: start.addingTimeInterval(60), reminderMinutes: 0)
        }
        event.reminderMinutes = 0
        event.reminderMode = .alarm
        let channels = ReminderScheduler.channels(events: full + [event], now: now)
        XCTAssertEqual(channels.notifications.count, 60)
        XCTAssertEqual(channels.alarms.first?.occurrence.event.id, event.id)
    }

    func testPastLeadTimeAndNewDraft() {
        let now = day(2026, 12, 19, hour: 14)
        var event = CalendarEvent.new(on: now)
        XCTAssertTrue(ReminderScheduler.plan(events: [event], now: now).isEmpty)
        event.adjustNewStart(now: now)
        XCTAssertGreaterThan(event.start.addingTimeInterval(-600), now)
        XCTAssertEqual(event.duration, 3600)
        XCTAssertEqual(CalendarMath.dayKey(event.start), 20261219)
        var old = CalendarEvent.new(on: day(2026, 12, 18))
        old.adjustNewStart(now: now)
        XCTAssertEqual(old.start, day(2026, 12, 18))
        old.repeatRule = .daily
        XCTAssertEqual(ReminderScheduler.plan(events: [old], now: now).first?.trigger,
                       day(2026, 12, 20).addingTimeInterval(-600))
    }

    func testDistantOneOffAndAnnualReminderAreNotLost() {
        let now = day(2026, 12, 19)
        var event = CalendarEvent.new(on: day(2027, 8, 1))
        let expected = day(2027, 8, 1).addingTimeInterval(-600)
        XCTAssertEqual(ReminderScheduler.plan(events: [event], now: now).first?.trigger, expected)
        event.start = day(2021, 8, 1)
        event.end = event.start.addingTimeInterval(3600)
        event.repeatRule = .yearly
        XCTAssertEqual(ReminderScheduler.plan(events: [event], now: now).first?.trigger, expected)
    }

    func testNotificationRequestHasSoundTitleAndTrigger() throws {
        let now = day(2026, 12, 19)
        var event = CalendarEvent.new(on: day(2026, 12, 20))
        event.title = "  出发  "
        event.location = "车站"
        let item = try XCTUnwrap(ReminderScheduler.plan(events: [event], now: now).first)
        let request = ReminderScheduler.notification(for: item, use24Hour: true)
        XCTAssertEqual(request.content.title, "出发")
        XCTAssertTrue(request.content.body.contains("车站"))
        XCTAssertNotNil(request.content.sound)
        XCTAssertEqual(request.content.userInfo["eventID"] as? String, event.id.uuidString)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(CalendarMath.calendar.date(from: trigger.dateComponents), item.trigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertTrue(UNUserNotificationCenter.current().delegate === CalendarNotificationDelegate.shared)
    }

    func testAlarmIdentifiersAcrossRefreshEditAndRepetition() throws {
        guard #available(iOS 26.0, *) else { return }
        let now = day(2026, 12, 19)
        var event = CalendarEvent.new(on: day(2026, 12, 20))
        event.reminderMode = .both
        event.repeatRule = .weekly
        func ids(_ event: CalendarEvent) -> [UUID] {
            ReminderScheduler.channels(events: [event], now: now).alarms.map { CalendarAlarms.id(for: $0) }
        }
        let baseline = ids(event)
        XCTAssertGreaterThan(baseline.count, 1)
        XCTAssertEqual(baseline, ids(event))
        XCTAssertEqual(Set(baseline).count, baseline.count)
        event.title = "新标题"
        XCTAssertTrue(Set(baseline).isDisjoint(with: ids(event)))
        event.title = ""
        event.reminderMinutes = 30
        XCTAssertTrue(Set(baseline).isDisjoint(with: ids(event)))
        XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: "NSAlarmKitUsageDescription"))
    }

    func testWeekClipsOvernightBlocksAndExcludesExactMidnight() throws {
        let start = day(2026, 12, 19, hour: 23)
        let end = day(2026, 12, 21, hour: 0)
        let event = CalendarEvent(start: start, end: end)
        let occurrence = try XCTUnwrap(event.occurrences(from: start, to: end).first)
        let segments = occurrence.timedSegments(in: CalendarMath.weekDates(start))
        XCTAssertEqual(segments.map(\.column), [5, 6])
        XCTAssertEqual(segments.map(\.startMinute), [1380, 0])
        XCTAssertEqual(segments.map(\.endMinute), [1440, 1440])
        XCTAssertEqual(Set(segments.map(\.id)).count, 2)
        XCTAssertTrue(occurrence.timedSegments(in: CalendarMath.weekDates(end)).isEmpty)
    }

    func testWeekClipsCarryInToMondayAndKeepsOriginalEvent() throws {
        let start = day(2026, 12, 20, hour: 23)
        let end = day(2026, 12, 21, hour: 2)
        let days = CalendarMath.weekDates(end)
        let event = CalendarEvent(start: start, end: end)
        let occurrence = try XCTUnwrap(event.occurrences(from: days[0], to: days[1]).first)
        let segments = occurrence.timedSegments(in: days)
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments.first?.startMinute, 0)
        XCTAssertEqual(segments.first?.endMinute, 120)
        XCTAssertEqual(segments.first?.occurrence.event.id, event.id)
    }
}
