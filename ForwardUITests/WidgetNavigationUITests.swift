#if DEBUG && targetEnvironment(simulator)
import XCTest

@MainActor
final class WidgetNavigationUITests: XCTestCase {
    private let app = XCUIApplication()

    func testColdAddLinkOpensExistingCreationSheet() {
        app.launchArguments = ["--storage-test-run", UUID().uuidString]
        app.open(URL(string: "forward-widget://add")!)
        XCTAssertTrue(app.textFields["event-creation-name"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Create Event"].exists)
    }

    func testWarmLinkWaitsForCreationDraft() {
        app.launchArguments = ["--storage-test-run", UUID().uuidString]
        app.launch()
        let add = app.buttons["persistent-add-event"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let name = app.textFields["event-creation-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Unfinished plan")

        XCUIDevice.shared.system.open(URL(string: "forward-widget://home")!)
        XCTAssertEqual(name.value as? String, "Unfinished plan")
        let hideKeyboard = app.buttons["Hide Keyboard"]
        if hideKeyboard.exists { hideKeyboard.tap() }
        let create = app.buttons["Create Event"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        let saved = app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@ AND NOT label BEGINSWITH 'Delete '", "Unfinished plan"
        )).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
    }

    func testWarmHomeLinkWaitsForDetailEditingToEnd() {
        app.launchArguments = ["--storage-test-run", UUID().uuidString]
        app.launch()
        let add = app.buttons["persistent-add-event"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let name = app.textFields["event-creation-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Concert draft")
        app.buttons["Hide Keyboard"].tap()
        app.buttons["Create Event"].tap()
        let card = app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@ AND NOT label BEGINSWITH 'Delete '", "Concert draft"
        )).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        app.buttons["Edit event"].tap()

        XCUIDevice.shared.system.open(URL(string: "forward-widget://home")!)
        XCTAssertTrue(app.buttons["Save changes"].exists)
        app.buttons["xmark"].tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5), "The deferred Home route should run when editing ends.")
    }

    func testWarmAddLinkWaitsForRecoverySheet() {
        app.launchArguments = ["--storage-test-run", UUID().uuidString, "--seed-legacy"]
        app.launch()
        let older = app.buttons["View older on-device events"]
        XCTAssertTrue(older.waitForExistence(timeout: 5))
        older.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))

        XCUIDevice.shared.system.open(URL(string: "forward-widget://add")!)
        let name = app.textFields["event-creation-name"]
        XCTAssertFalse(name.exists)
        XCTAssertTrue(done.exists)
        done.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5), "The deferred Add route should run when recovery closes.")
    }
}
#endif
