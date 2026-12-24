#if DEBUG && targetEnvironment(simulator)
import XCTest

@MainActor
final class EventStorageRecoveryUITests: XCTestCase {
    private let app = XCUIApplication()
    private let runID = UUID().uuidString

    private func launch(_ flags: String...) {
        app.terminate()
        app.launchArguments = ["--storage-test-run", runID] + flags
        app.launch()
    }

    private func create(_ title: String) {
        app.buttons["persistent-add-event"].tap()
        let name = app.textFields["event-creation-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText(title)
        app.buttons["Hide Keyboard"].tap()
        app.buttons["Create Event"].tap()
        XCTAssertTrue(card(title).waitForExistence(timeout: 5))
    }

    private func cards(_ title: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label BEGINSWITH 'Delete '", title))
    }

    private func card(_ title: String) -> XCUIElement {
        cards(title).firstMatch
    }

    private var older: XCUIElement { app.buttons["View older on-device events"] }
    private var unavailable: XCUIElement { app.staticTexts["Events temporarily unavailable"] }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openPicnic() {
        XCTAssertTrue(older.waitForExistence(timeout: 5))
        older.tap()
        let picnic = card("Fallback picnic")
        XCTAssertTrue(picnic.waitForExistence(timeout: 5))
        picnic.tap()
        XCTAssertTrue(app.staticTexts["Bring a blanket"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Edit event"].exists)
        XCTAssertFalse(app.buttons["Delete"].exists)
        XCTAssertFalse(app.buttons["Restore"].exists)
    }

    func testPrimaryFailureAllowsReadOnlyBrowsingAndRetry() {
        launch("--seed-legacy", "--fail-primary-open", "--fail-once")
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["persistent-add-event"].exists)
        capture("Unavailable")
        openPicnic()
        capture("Details")
        app.buttons["Done"].tap()
        app.buttons["Retry"].tap()
        XCTAssertTrue(older.waitForExistence(timeout: 5))
        XCTAssertFalse(card("Fallback picnic").exists)
        create("Cloud concert")
        capture("Home")
        openPicnic()
    }

    func testHealthyPrimaryThenFailureThenRelaunch() {
        launch("--seed-legacy")
        create("Cloud concert")
        launch("--fail-primary-open")
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        openPicnic()
        launch("--fail-past-list-read", "--fail-once")
        XCTAssertTrue(card("Cloud concert").waitForExistence(timeout: 5))
        XCTAssertEqual(cards("Cloud concert").count, 1)
        XCTAssertFalse(card("Fallback picnic").exists)
        app.buttons["Past"].tap()
        let listError = app.staticTexts["Couldn’t load events"]
        let emptyPast = app.staticTexts["No past events yet"]
        XCTAssertTrue(listError.waitForExistence(timeout: 5))
        XCTAssertFalse(emptyPast.exists)
        XCTAssertFalse(unavailable.exists)
        app.buttons["Retry"].tap()
        XCTAssertTrue(emptyPast.waitForExistence(timeout: 5))
        XCTAssertFalse(listError.exists)
        XCTAssertFalse(card("Fallback picnic").exists)
        openPicnic()
    }

    func testIndependentReadFailuresAndRetries() {
        launch("--seed-legacy", "--fail-primary-read", "--fail-legacy-read", "--fail-once")
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        older.tap()
        let retry = app.buttons["Retry reading older events"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        retry.tap()
        XCTAssertTrue(card("Fallback picnic").waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        app.buttons["Retry"].tap()
        XCTAssertTrue(app.buttons["persistent-add-event"].waitForExistence(timeout: 5))
        launch("--fail-legacy-read")
        older.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        create("Primary still works")
    }

    func testEmptyAndAbsentLegacyStores() {
        launch("--empty-legacy")
        XCTAssertTrue(older.waitForExistence(timeout: 5))
        older.tap()
        XCTAssertTrue(app.staticTexts["No older events"].waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments = ["--storage-test-run", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["persistent-add-event"].waitForExistence(timeout: 5))
        XCTAssertFalse(older.exists)
    }
}
#endif
