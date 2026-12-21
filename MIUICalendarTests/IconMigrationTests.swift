import XCTest
import UIKit
@testable import MIUICalendar

@MainActor
private final class TestIconApplication: IconApplication {
    var supportsAlternateIcons = true
    var applicationState = UIApplication.State.active
    var alternateIconName: String?
    var requests: [String?] = []
    var ignoreChange = false
    var rejectChange = false

    func applyIcon(_ name: String?) async throws {
        requests.append(name)
        if rejectChange { throw CocoaError(.fileReadNoSuchFile) }
        if !ignoreChange { alternateIconName = name }
    }
}

@MainActor
final class IconMigrationTests: XCTestCase {
    private var sunday: Date { CalendarMath.date(year: 2026, month: 12, day: 20)! }

    private func settle(_ icon: CalendarIcon) async {
        for _ in 0..<100 where icon.updating { await Task.yield() }
        XCTAssertFalse(icon.updating)
    }

    func testSameDayUpgradeChangesKeyOnlyOnceEvenWithTwoActivationEvents() async {
        let app = TestIconApplication()
        app.alternateIconName = "Today20W1"
        let icon = CalendarIcon(app: app)
        icon.update(enabled: true, now: sunday)
        icon.update(enabled: true, now: sunday)
        await settle(icon)
        icon.update(enabled: true, now: sunday)
        await settle(icon)
        XCTAssertEqual(app.requests, ["CalendarDateV2D20W1"])
        XCTAssertNil(icon.failure)
        icon.update(enabled: true, now: CalendarMath.add(.day, value: 1, to: sunday))
        await settle(icon)
        XCTAssertEqual(app.alternateIconName, "CalendarDateV2D21W2")
    }

    func testOptOutClearsObsoleteIconAndNeverEnablesDates() async {
        let app = TestIconApplication()
        let icon = CalendarIcon(app: app)
        icon.update(enabled: false, now: sunday)
        XCTAssertTrue(app.requests.isEmpty)
        app.alternateIconName = "Today20W1"
        icon.update(enabled: false, now: sunday)
        await settle(icon)
        XCTAssertEqual(app.requests, [nil])
        XCTAssertNil(app.alternateIconName)
    }

    func testBackgroundAndUnsupportedInstallsDoNotAttemptChanges() async {
        let app = TestIconApplication()
        let icon = CalendarIcon(app: app)
        app.applicationState = .background
        icon.update(enabled: true, now: sunday)
        app.applicationState = .active
        app.supportsAlternateIcons = false
        icon.update(enabled: true, now: sunday)
        await settle(icon)
        XCTAssertTrue(app.requests.isEmpty)
        app.supportsAlternateIcons = true
        icon.update(enabled: true, now: sunday)
        await settle(icon)
        XCTAssertEqual(app.alternateIconName, "CalendarDateV2D20W1")
    }

    func testReadbackFailureStopsPromptsAndAllowsManualRetry() async {
        for silentlyIgnored in [true, false] {
            let app = TestIconApplication()
            app.ignoreChange = silentlyIgnored
            app.rejectChange = !silentlyIgnored
            let icon = CalendarIcon(app: app)
            icon.update(enabled: true, now: sunday)
            await settle(icon)
            XCTAssertNotNil(icon.failure)
            icon.update(enabled: true, now: sunday)
            await settle(icon)
            XCTAssertEqual(app.requests.count, 1)
            app.ignoreChange = false
            app.rejectChange = false
            icon.update(enabled: true, manual: true, now: sunday)
            await settle(icon)
            XCTAssertNil(icon.failure)
            XCTAssertEqual(app.requests.count, 2)
            XCTAssertEqual(app.alternateIconName, "CalendarDateV2D20W1")
        }
    }
}
