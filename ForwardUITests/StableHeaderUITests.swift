#if DEBUG && targetEnvironment(simulator)
import XCTest

@MainActor
final class StableHeaderUITests: XCTestCase {
    private let app = XCUIApplication()
    private var title: XCUIElement { app.buttons["Scroll to top"] }
    private var isDuoSimulator: Bool { ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4" }

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { app.terminate() }

    func testTitleStaysFixedAcrossEmptyAndPopulatedLists() {
        for largeText in [false, true] {
            launch(profile: "archive-heavy", largeText: largeText)
            deleteEvent("Next adventure")
            assertSelectUnavailableOnEmptyList()
            let baseline = title.frame
            attach("Empty Future \(largeText)")
            for _ in 0..<3 {
                app.buttons["Past"].tap()
                assertSelectEnabled()
                assertTitle(at: baseline)
                app.buttons["Future"].tap()
                assertSelectUnavailableOnEmptyList()
                assertTitle(at: baseline)
            }
            app.buttons["Past"].tap()
            attach("Populated Past \(largeText)")

            launch(profile: "typical", largeText: largeText)
            let populated = title.frame
            app.buttons["Past"].tap()
            deleteEvent("Board game night")
            deleteEvent("Lakeside sketching afternoon")
            assertSelectUnavailableOnEmptyList()
            assertTitle(at: populated)
            for _ in 0..<3 {
                app.buttons["Future"].tap()
                assertSelectEnabled()
                assertTitle(at: populated)
                app.buttons["Past"].tap()
                assertTitle(at: populated)
            }
            attach("Empty Past \(largeText)")
        }
    }

    func testSelectionKeepsTitleFixedAndActionsReachable() {
        for largeText in [false, true] {
            launch(profile: "typical", largeText: largeText)
            for tab in ["Future", "Past"] {
                app.buttons[tab].tap()
                let baseline = title.frame
                let tabsAndList = [app.buttons["Future"], app.buttons["Past"], app.scrollViews.firstMatch]
                let frames = tabsAndList.map(\.frame)
                if !largeText && !isDuoSimulator {
                    XCTAssertEqual(title.frame.midY, app.buttons["Select"].frame.midY, accuracy: 1)
                }
                XCTAssertTrue(app.buttons["persistent-add-event"].isHittable)
                attach("\(tab) before selection \(largeText)")
                app.buttons["Select"].tap()
                app.assertSelectionCount(0)
                if isDuoSimulator {
                    XCTAssertEqual(tabsAndList.map(\.frame), frames)
                    XCTAssertTrue(frames.allSatisfy { !title.frame.intersects($0) })
                }
                assertTitle(at: baseline)
                assertControl(app.buttons["Cancel"])
                assertControl(app.buttons["Trash"], enabled: false)
                let eventName = tab == "Future" ? "Coffee and a good book" : "Board game night"
                let event = app.scrollViews.staticTexts[eventName]
                if !event.isHittable { app.scrollViews.firstMatch.swipeUp() }
                event.tap()
                app.assertSelectionCount(1)
                assertTitle(at: baseline)
                app.buttons["Trash"].tap()
                XCTAssertTrue(app.alerts.buttons["Delete"].waitForExistence(timeout: 5))
                app.alerts.buttons["Cancel"].tap()
                assertTitle(at: baseline)
                attach("\(tab) selection \(largeText)")
                app.buttons["Cancel"].tap()
                if isDuoSimulator { XCTAssertEqual(tabsAndList.map(\.frame), frames) }
                assertTitle(at: baseline)
            }
        }
    }

    func testFirstInsertionAndLastDeletionKeepTitleFixed() {
        for largeText in [false, true] {
            launch(profile: "empty", largeText: largeText)
            let baseline = title.frame
            assertSelectUnavailableOnEmptyList()
            let add = app.buttons["persistent-add-event"]
            if !add.isHittable { app.scrollViews.firstMatch.swipeUp() }
            add.tap()
            let name = app.textFields["event-creation-name"]
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            name.tap()
            name.typeText("Header anchor event")
            app.buttons["Hide Keyboard"].tap()
            let save = app.buttons["Create Event"]
            if !save.isHittable { app.swipeUp() }
            save.tap()
            assertSelectEnabled()
            assertTitle(at: baseline)
            deleteEvent("Header anchor event")
            assertSelectUnavailableOnEmptyList()
            assertTitle(at: baseline)
            attach("First insertion and last deletion \(largeText)")
        }
    }

    func testSelectionAddAndTrashHaveSeparateFramesAndTouchTargets() throws {
        try XCTSkipIf(isDuoSimulator, "On Duo, Cancel replaces Add during selection.")
        for largeText in [false, true] {
            launch(profile: "typical", largeText: largeText)
            app.buttons["Select"].tap()
            XCTAssertTrue(app.staticTexts["0 selected"].waitForExistence(timeout: 5))
            let add = app.buttons["persistent-add-event"]
            let trash = app.buttons["Trash"]
            XCTAssertFalse(add.frame.intersects(trash.frame), "Add must not expose the Trash button's frame")
            for point in [CGVector(dx: 0.5, dy: 0.5), CGVector(dx: 0.1, dy: 0.1)] {
                add.coordinate(withNormalizedOffset: point).tap()
                let field = app.textFields["event-creation-name"]
                XCTAssertTrue(field.waitForExistence(timeout: 5))
                app.buttons["cancel-event-creation"].tap()
                XCTAssertTrue(field.waitForNonExistence(timeout: 5))
                XCTAssertTrue(app.staticTexts["0 selected"].exists)
            }
        }
    }

    private func assertSelectEnabled() {
        let select = app.buttons["Select"]
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        XCTAssertTrue(select.isEnabled)
    }

    private func assertSelectUnavailableOnEmptyList() {
        if isDuoSimulator {
            let select = app.buttons["duo-select-events"]
            XCTAssertTrue(select.waitForExistence(timeout: 5))
            XCTAssertFalse(select.isEnabled)
        } else {
            XCTAssertFalse(app.buttons["Select"].exists)
        }
    }

    private func launch(profile: String, largeText: Bool) {
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["--sample-data", "--sample-profile", profile, "--reset-sample-data"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
    }

    private func deleteEvent(_ name: String) {
        // Creation feedback can temporarily cover the row's delete hit target.
        XCTAssertTrue(app.staticTexts["Event created successfully"].waitForNonExistence(timeout: 5))
        let delete = app.scrollViews.buttons["Delete \(name)"]
        for _ in 0..<8 {
            if delete.exists && delete.isHittable { break }
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(delete.isHittable)
        delete.tap()
        XCTAssertTrue(app.alerts.buttons["Delete"].waitForExistence(timeout: 5))
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(delete.waitForNonExistence(timeout: 5))
    }

    private func assertTitle(at baseline: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        let actual = title.frame
        XCTAssertEqual(actual.minX, baseline.minX, accuracy: 1, file: file, line: line)
        XCTAssertEqual(actual.minY, baseline.minY, accuracy: 1, file: file, line: line)
        XCTAssertEqual(actual.width, baseline.width, accuracy: 1, file: file, line: line)
        XCTAssertEqual(actual.height, baseline.height, accuracy: 1, file: file, line: line)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(actual), file: file, line: line)
        XCTAssertEqual(app.buttons.matching(identifier: "Scroll to top").count, 1, file: file, line: line)
    }

    private func assertControl(_ control: XCUIElement, enabled: Bool = true) {
        XCTAssertTrue(control.exists)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(control.frame))
        // AX frames can report 44 as 43.99999999999997 after coordinate conversion.
        XCTAssertGreaterThanOrEqual(control.frame.width, 44 - 0.001)
        XCTAssertGreaterThanOrEqual(control.frame.height, 44 - 0.001)
        XCTAssertFalse(control.frame.intersects(title.frame))
        if enabled { XCTAssertTrue(control.isHittable) }
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.headerScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
