import XCTest

// Dedicated scheme for the disposable CI simulator. Never edit a user's Home Screen.
@MainActor
final class CalendarInteractionTests: XCTestCase {
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tab(_ app: XCUIApplication, _ index: Int) -> XCUIElement {
        if #available(iOS 26, *) {
            let bar = app.tabBars.firstMatch
            let name = ["year", "month", "week", "day"][index]
            let identified = bar.buttons["calendar.tab." + name]
            return identified.exists ? identified : bar.buttons.element(boundBy: index)
        }
        return app.buttons[["年视图", "月视图", "周视图", "日视图"][index]]
    }

    private func assertSelected(_ item: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: item)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 4), .completed, file: file, line: line)
    }

    func testGlassTabTracking() throws {
        guard #available(iOS 26, *) else { throw XCTSkip("Liquid Glass requires iOS 26") }
        let app = XCUIApplication()
        app.launchEnvironment["CALENDAR_PREVIEW_MODE"] = "year"
        app.launchEnvironment["CALENDAR_RECORD_TABS"] = "1"
        app.launchArguments = ["-settings.updateIcon", "YES"]
        app.launch()
        if app.alerts.firstMatch.waitForExistence(timeout: 2) {
            app.alerts.firstMatch.buttons.firstMatch.tap()
        }
        capture("GlassStart")
        guard app.tabBars.firstMatch.waitForExistence(timeout: 5) else {
            print("No native bar: \(app.debugDescription.suffix(2000))")
            return XCTFail("Expected a native UITabBar")
        }
        let bar = app.tabBars.firstMatch
        print("Native tabs: \(bar.debugDescription.prefix(1800))")
        XCTAssertEqual(bar.buttons.count, 4)
        let year = tab(app, 0), month = tab(app, 1), week = tab(app, 2), day = tab(app, 3)
        assertSelected(year)
        func scrub(_ start: XCUIElement, _ end: XCUIElement) {
            let center = CGVector(dx: 0.5, dy: 0.5)
            start.coordinate(withNormalizedOffset: center).press(
                forDuration: 0.45, thenDragTo: end.coordinate(withNormalizedOffset: center),
                withVelocity: XCUIGestureVelocity(rawValue: 110), thenHoldForDuration: 0.4)
            assertSelected(end)
        }
        scrub(year, month)
        XCTAssertTrue(app.buttons["展开日程"].waitForExistence(timeout: 3))
        scrub(month, day)
        capture("GlassDay")
        scrub(day, week)
        capture("GlassWeek")
        scrub(week, year)
        XCTAssertTrue(app.buttons["11月"].firstMatch.waitForExistence(timeout: 3))
        capture("GlassEnd")
    }

    func testMonthGestures() {
        let app = XCUIApplication()
        app.launchEnvironment["CALENDAR_PREVIEW_MODE"] = "month"
        app.launchArguments = ["-settings.updateIcon", "YES"]
        app.launch()
        if app.alerts.firstMatch.waitForExistence(timeout: 2) {
            app.alerts.firstMatch.buttons.firstMatch.tap()
        }
        let collapse = app.buttons["展开日程"]
        let expand = app.buttons["收起日程"]
        guard collapse.waitForExistence(timeout: 6) else {
            capture("MonthInitial")
            XCTFail("Month handle missing")
            return
        }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.51, dy: 0.48))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.51, dy: 0.20))
        start.press(forDuration: 0.08, thenDragTo: end)
        XCTAssertTrue(expand.waitForExistence(timeout: 3))
        capture("WeekFold")
        end.press(forDuration: 0.08, thenDragTo: start)
        XCTAssertTrue(collapse.waitForExistence(timeout: 3))
        capture("MonthOpen")
        let month = tab(app, 1)
        let week = tab(app, 2)
        let day = tab(app, 3)
        month.press(forDuration: 0.1, thenDragTo: week)
        assertSelected(week)
        capture("TabWeek")
        day.tap()
        assertSelected(day)
        month.tap()
        XCTAssertTrue(collapse.waitForExistence(timeout: 3))
        tab(app, 0).tap()
        app.buttons["11月"].firstMatch.tap()
        XCTAssertTrue(collapse.waitForExistence(timeout: 3))
        assertSelected(month)
        capture("FromYear")
    }

    func testMonthToYearRepeatedTaps() {
        let app = XCUIApplication()
        app.launchEnvironment["CALENDAR_PREVIEW_MODE"] = "month"
        app.launchEnvironment["CALENDAR_FRAME_PROBE"] = "1"
        app.launchArguments = ["-settings.updateIcon", "YES"]
        app.launch()
        if app.alerts.firstMatch.waitForExistence(timeout: 2) {
            app.alerts.firstMatch.buttons.firstMatch.tap()
        }
        let year = tab(app, 0), month = tab(app, 1)
        for index in 1...3 {
            XCTAssertTrue(app.buttons["展开日程"].waitForExistence(timeout: 4))
            year.tap()
            assertSelected(year)
            XCTAssertTrue(app.buttons["11月"].firstMatch.waitForExistence(timeout: 4))
            sleep(1)
            if index == 1 { capture("YearAfterTap") }
            month.tap()
            assertSelected(month)
        }
    }

    func testSaveReminderOnDisposableSimulator() throws {
        #if targetEnvironment(simulator)
        guard #available(iOS 26, *),
              ProcessInfo.processInfo.environment["CALENDAR_DISPOSABLE_SIMULATOR"] == "YES"
        else { throw XCTSkip("Only exercise permissions on the disposable CI simulator") }
        let app = XCUIApplication()
        app.launchEnvironment["CALENDAR_REMINDER_PROBE"] = "1"
        app.launchArguments = ["-settings.updateIcon", "YES", "-settings.defaultReminderMode", "both"]
        app.launch()
        if app.alerts.firstMatch.waitForExistence(timeout: 2) {
            app.alerts.firstMatch.buttons.firstMatch.tap()
        }
        let add = app.buttons["新建日程"].firstMatch
        guard add.waitForExistence(timeout: 5) else { return XCTFail("Add event missing") }
        add.tap()
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 4))
        capture("ReminderEditor")
        title.tap()
        title.typeText("Reminder probe")
        app.buttons["保存"].firstMatch.tap()
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for index in 1...2 {
            let prompt = board.alerts.firstMatch
            guard prompt.waitForExistence(timeout: 5) else { break }
            capture("Permission\(index)")
            let allow = prompt.buttons.matching(NSPredicate(
                format: "label IN %@", ["Allow", "允许", "OK", "好"])).firstMatch
            guard allow.exists else { break }
            allow.tap()
            sleep(1)
        }
        sleep(2)
        capture("ReminderResult")
        if app.alerts.firstMatch.exists {
            print("Reminder diagnostic: \(app.alerts.firstMatch.debugDescription.prefix(1600))")
        }
        XCTAssertFalse(app.alerts["未能保存更改"].exists)
        XCTAssertFalse(app.textFields.firstMatch.exists && !app.alerts.firstMatch.exists)
        sleep(8)
        capture("ForegroundCheck")
        #else
        throw XCTSkip("Never create probe events on physical devices")
        #endif
    }

    func testSimulatorHomeAppearance() throws {
        #if targetEnvironment(simulator)
        let ci = ProcessInfo.processInfo.environment["CALENDAR_DISPOSABLE_SIMULATOR"]
        guard #available(iOS 18, *), ci == "YES" else { throw XCTSkip("Disposable iOS 18 simulator only") }
        let app = XCUIApplication()
        app.launchArguments = ["-settings.updateIcon", "YES"]
        app.launch()
        if app.alerts.firstMatch.waitForExistence(timeout: 2) {
            app.alerts.firstMatch.buttons.firstMatch.tap()
        }
        XCUIDevice.shared.press(.home)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let blank = board.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.67))
        sleep(3)
        capture("FirstReturn")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        sleep(1)
        XCUIDevice.shared.press(.home)
        sleep(4)
        capture("BeforeAppearance")
        blank.press(forDuration: 1.8)
        func tapLabel(_ value: String) -> Bool {
            let element = board.descendants(matching: .any).matching(
                NSPredicate(format: "label ==[c] %@ OR identifier ==[c] %@", value, value)
            ).firstMatch
            guard element.waitForExistence(timeout: 3), element.isHittable else { return false }
            element.tap()
            return true
        }
        capture("EditHome")
        guard tapLabel("Edit") else { throw XCTSkip("No Home Screen editing UI") }
        capture("EditMenu")
        guard tapLabel("Customize") else { throw XCTSkip("No icon customization menu") }
        sleep(1)
        capture("Customization")
        guard tapLabel("Dark") else { throw XCTSkip("Dark appearance not exposed by this simulator") }
        sleep(2)
        capture("SelectedDark")
        blank.tap()
        sleep(1)
        if board.buttons["Done"].exists { board.buttons["Done"].tap() }
        sleep(1)
        capture("HomeDark")
        #else
        throw XCTSkip("This test never customizes a physical device")
        #endif
    }
}
