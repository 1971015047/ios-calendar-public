import XCTest
import SwiftUI
import UIKit
import WidgetKit
@testable import MIUICalendar

@MainActor
final class WidgetTests: XCTestCase {
    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        let day = CalendarMath.startOfDay(CalendarMath.date(year: y, month: m, day: d)!)
        return CalendarMath.add(.hour, value: h, to: day)
    }

    func testAlternateIconsUseLocalDayAndSundayFirstWeekday() {
        XCTAssertEqual(CalendarIcon.name(for: at(2026, 12, 19, 12)), "CalendarDateV2D19W7")
        XCTAssertEqual(CalendarIcon.name(for: at(2026, 12, 20, 12)), "CalendarDateV2D20W1")
        XCTAssertEqual(CalendarIcon.name(for: at(2027, 1, 1, 12)), "CalendarDateV2D01W6")
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let variants = icons?["CFBundleAlternateIcons"] as? [String: Any]
        XCTAssertEqual(variants?.count, 217)
        XCTAssertNil(variants?["Today20W1"])
        for d in 1...31 {
            for w in 1...7 {
                XCTAssertNotNil(variants?[String(format: "CalendarDateV2D%02dW%d", d, w)])
            }
        }
    }

    func testCrossYearAndMidnightTimeline() {
        let date = at(2026, 12, 31, 10)
        let data = WidgetSnapshot.demonstration(on: date)
        let updates = data.timeline(from: date, agenda: true)
        XCTAssertEqual(updates.first, date)
        XCTAssertTrue(updates.contains(at(2026, 12, 31, 11)))
        XCTAssertTrue(updates.contains(at(2027, 1, 1)))
        XCTAssertEqual(data.timeline(from: date, agenda: false).count, 4)
        let tomorrow = WidgetDay(date: at(2027, 1, 1), snapshot: data, year: YearContextBuilder.build(year: 2027))
        XCTAssertEqual(tomorrow.day.dayKey, 20270101)
        XCTAssertEqual(tomorrow.milestones.first?.days, 1)
        XCTAssertEqual(tomorrow.month.month, 1)
    }

    func testExtensionIsEmbeddedAndUsesTheHostsGroup() throws {
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let ext = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("CalendarWidgets.appex")))
        let metadata = try XCTUnwrap(ext.infoDictionary?["NSExtension"] as? [String: Any])
        XCTAssertEqual(metadata["NSExtensionPointIdentifier"] as? String, "com.apple.widgetkit-extension")
        XCTAssertEqual(ext.infoDictionary?["CalendarAppGroup"] as? String,
                       Bundle.main.infoDictionary?["CalendarAppGroup"] as? String)
        XCTAssertNotNil(ext.url(forResource: "holidays", withExtension: "json"))
    }

    func testCompactAndSixWeekMonthsKeepFirstAndLastDay() {
        let year = YearContextBuilder.build(year: 2021)
        for (month, count) in [(2, 4), (5, 6)] {
            let info = WidgetDay(date: at(2021, month, 1), snapshot: .init(), year: year)
            let days = info.month.weeks.prefix(info.month.visibleRows).flatMap { $0 }.filter { $0.month == month }
            XCTAssertEqual(info.month.visibleRows, count)
            XCTAssertEqual(days.first?.day, 1)
            XCTAssertEqual(days.last?.day, CalendarMath.daysInMonth(info.date))
        }
    }

    func testSnapshotPrivacyAndHiddenCategories() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let snapshot = file.appendingPathExtension("widget")
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.removeItem(at: snapshot)
        }
        let settings = AppSettings(defaults: defaults)
        let store = EventStore(fileURL: file)
        let item = CalendarEvent(title: "会议", notes: "私密备注", location: "私密地址",
                                 start: at(2026, 12, 20, 10), end: at(2026, 12, 20, 11), categoryID: "work")
        XCTAssertTrue(store.add(item))
        XCTAssertNil(store.widgetSnapshot(settings: settings).records)
        settings.widgetEvents = true
        let visible = store.widgetSnapshot(settings: settings)
        try visible.save(to: snapshot)
        XCTAssertEqual(WidgetSnapshot.read(from: snapshot), visible)
        XCTAssertEqual(visible.records?.first?.title, "会议")
        let raw = try String(contentsOf: snapshot, encoding: .utf8)
        XCTAssertFalse(raw.contains("私密"))
        XCTAssertTrue(store.toggleVisibility(id: "work"))
        XCTAssertEqual(store.widgetSnapshot(settings: settings).records, [])
        settings.widgetEvents = false
        try store.widgetSnapshot(settings: settings).save(to: snapshot)
        XCTAssertNil(WidgetSnapshot.read(from: snapshot).records)
    }

    func testMissingGroupAndEndOfYearFestivalFallback() {
        let date = at(2026, 12, 31, 12)
        let info = WidgetDay(date: date, snapshot: .read(from: nil), year: YearContextBuilder.build(year: 2026))
        XCTAssertNil(info.snapshot.records)
        XCTAssertFalse(info.milestones.isEmpty)
        XCTAssertTrue(info.milestones.contains { $0.title == "元旦" && $0.days == 1 })
        XCTAssertEqual(WidgetDestination(CalendarCard.agenda.link(for: info))?.action, .settings)
    }

    func testLinksValidateDatesAndActions() {
        let date = at(2028, 2, 29)
        let route = WidgetDestination(WidgetDestination.link(.add, date))
        XCTAssertEqual(route?.date, date)
        XCTAssertEqual(route?.action, .add)
        for value in ["miuicalendar://day/20260229", "miuicalendar://delete/20261220", "https://day/20261220"] {
            XCTAssertNil(WidgetDestination(URL(string: value)!))
        }
    }

    func testRecurringAndOngoingEventsAreVisibleUntilEnd() {
        let item = CalendarEvent(title: "跨夜", start: at(2025, 12, 19, 23), end: at(2025, 12, 20, 2),
                                 categoryID: "anniversary", repeatRule: .yearly)
        let data = WidgetSnapshot(records: [WidgetRecord(item)])
        XCTAssertEqual(data.upcoming(at: at(2026, 12, 20, 1)).count, 1)
        XCTAssertTrue(data.upcoming(at: at(2026, 12, 20, 2)).isEmpty)
        XCTAssertEqual(WidgetDay(date: at(2026, 12, 20, 1), snapshot: data,
                                 year: YearContextBuilder.build(year: 2026)).milestones.first?.days, 0)
    }

    func testRenderAllCardSizesInBothAppearances() throws {
        let date = at(2026, 10, 16, 10)
        let info = WidgetDay(date: date, snapshot: .demonstration(on: date), year: YearContextBuilder.build(year: 2026))
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CardPreviews")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var count = 0
        for style in CalendarCard.allCases {
            for family in style.sizes {
                let width: CGFloat = family == .systemSmall ? 170 : 364
                let height: CGFloat = family == .systemLarge ? 382 : 170
                for dark in [false, true] {
                    let card = CalendarCardView(style: style, family: family, info: info)
                        .frame(width: width, height: height)
                        .background(dark ? Color(white: 0.11) : Color.white)
                        .environment(\.colorScheme, dark ? .dark : .light)
                    let renderer = ImageRenderer(content: card)
                    renderer.scale = 3
                    let png = try XCTUnwrap(renderer.uiImage?.pngData())
                    let file = "\(style.rawValue)-\(family.rawValue)\(dark ? "-dark" : "").png"
                    try png.write(to: folder.appendingPathComponent(file))
                    count += 1
                }
            }
        }
        XCTAssertEqual(count, 20)
    }
}
