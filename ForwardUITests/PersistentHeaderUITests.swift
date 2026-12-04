#if DEBUG && targetEnvironment(simulator)
import XCTest

@MainActor
final class PersistentHeaderUITests: XCTestCase {
    private let app = XCUIApplication()
    private var list: XCUIElement { app.scrollViews.firstMatch }
    private var addEvent: XCUIElement { app.buttons["persistent-add-event"] }
    private var titleButton: XCUIElement { app.buttons["Scroll to top"] }
    private var isDuoSimulator: Bool { ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4" }

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { app.terminate() }

    func testDuoAddEventStaysAtBottomRightWhileScrolling() throws {
        try XCTSkipUnless(isDuoSimulator)
        launch(profile: "busy")
        XCTAssertTrue(addEvent.waitForExistence(timeout: 5))

        let initialFrame = addEvent.frame
        XCTAssertGreaterThan(initialFrame.midY, list.frame.midY)
        XCTAssertGreaterThan(initialFrame.midX, app.buttons["Past"].frame.midX)
        XCTAssertGreaterThanOrEqual(list.frame.maxY, initialFrame.midY, "The list should scroll beside Add Event")
        let firstCard = card("Busy event 101")
        XCTAssertTrue(firstCard.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(firstCard.frame.maxX, initialFrame.minX, "Cards should stay clear of the corner action")
        let rightMargin = app.windows.firstMatch.frame.maxX - initialFrame.maxX
        XCTAssertGreaterThanOrEqual(rightMargin, 0, "Add Event must stay inside the display")
        XCTAssertLessThanOrEqual(rightMargin, 20, "Add Event should hug the display edge")
        list.swipeUp()
        XCTAssertEqual(addEvent.frame, initialFrame)
        XCTAssertTrue(addEvent.isHittable)
    }

    func testAddEventIsReachableWithVoiceOverLabelAndKeepsPastSelected() {
        for largeText in [false, true] {
            launch(profile: "archive-heavy", largeText: largeText)
            app.buttons["Past"].tap()
            let pastEvent = card("Archived memory 1")
            XCTAssertTrue(pastEvent.waitForExistence(timeout: 5))

            let actions = app.buttons.matching(NSPredicate(format: "label == %@", "Add Event"))
            XCTAssertEqual(actions.count, 1)
            let action = actions.firstMatch
            XCTAssertTrue(action.isHittable)
            XCTAssertGreaterThanOrEqual(action.frame.width, 44 - 0.001)
            XCTAssertGreaterThanOrEqual(action.frame.height, 44 - 0.001)
            let visibleCardFrame = pastEvent.frame.intersection(list.frame)
            XCTAssertFalse(action.frame.intersects(visibleCardFrame))
            attach(largeText ? "Add Event and Past at largest text size" : "Add Event and Past at standard text size")

            action.tap()
            let name = app.textFields["event-creation-name"]
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            closeCreation()
            XCTAssertTrue(pastEvent.isHittable)
            XCTAssertTrue(action.isHittable)
        }
    }

    func testTitleReturnsBothLongListsToTheirOriginalTop() {
        launch(profile: "busy")
        for (tab, firstTitle) in [("Future", "Busy event 101"), ("Past", "Busy event 100")] {
            app.buttons[tab].tap()
            let first = card(firstTitle)
            XCTAssertTrue(first.waitForExistence(timeout: 10))
            let originalTop = first.frame.minY - list.frame.minY
            for _ in 0..<5 { list.swipeUp() }
            XCTAssertFalse(first.isHittable)
            titleButton.doubleTap()
            let atTop = NSPredicate { _, _ in
                first.exists && self.list.frame.contains(first.frame)
                    && abs(first.frame.minY - self.list.frame.minY - originalTop) <= 2
            }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: atTop, object: nil)], timeout: 5), .completed)
            titleButton.tap()
            XCTAssertEqual(first.frame.minY - list.frame.minY, originalTop, accuracy: 2)
            attach("\(tab) title returned to true top")
            first.tap()
            XCTAssertTrue(app.buttons["Edit event"].waitForExistence(timeout: 5))
            app.buttons["Back"].tap()
        }
    }

    func testTitleKeepsEmptyAndShortListsStable() {
        for profile in ["empty", "archive-heavy"] {
            launch(profile: profile)
            let content = profile == "empty" ? app.buttons["inline-add-event"] : card("Next adventure")
            XCTAssertTrue(content.waitForExistence(timeout: 10))
            let originalFrame = content.frame
            titleButton.doubleTap()
            XCTAssertEqual(content.frame, originalFrame)
            if profile == "empty" {
                app.buttons["Past"].tap()
                let empty = app.staticTexts["No past events yet"]
                XCTAssertTrue(empty.waitForExistence(timeout: 5))
                let emptyFrame = empty.frame
                titleButton.doubleTap()
                XCTAssertEqual(empty.frame, emptyFrame)
            }
        }
    }

    func testAddRemainsReachableAtTopMiddleAndBottomAndCancelPreservesPosition() {
        launch(profile: "busy")
        XCTAssertTrue(card("Busy event 101").waitForExistence(timeout: 10))
        assertCanCancelDraft(at: card("Busy event 101"))
        for _ in 0..<5 { list.swipeUp() }
        let middle = visibleCard()
        attach("Busy middle event space")
        assertCanCancelDraft(at: middle)
        // A fast drag traverses the long list without relying on lazy offscreen elements.
        let last = card("Busy event 300")
        for _ in 0..<80 {
            if last.exists && last.isHittable { break }
            list.swipeUp(velocity: .fast)
        }
        XCTAssertTrue(card("Busy event 300").isHittable)
        assertCanCancelDraft(at: card("Busy event 300"))
        tapEdge(titleButton)
        let returnedToTop = NSPredicate { _, _ in self.card("Busy event 101").isHittable }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: returnedToTop, object: nil)], timeout: 5),
                       .completed, "The title must return from the bottom of the Future list")
        relaunch(profile: "busy")
        XCTAssertTrue(card("Busy event 101").waitForExistence(timeout: 10))
        XCTAssertFalse(card("Cancelled header draft").exists)
    }

    func testHeaderCreationSavesExactlyOneEventAndPersists() {
        launch(profile: "empty")
        XCTAssertTrue(addEvent.waitForExistence(timeout: 10))
        tapEdge(addEvent)
        let name = app.textFields["event-creation-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Persistent header event")
        dismissKeyboard()
        app.buttons["Create Event"].tap()
        XCTAssertTrue(card("Persistent header event").waitForExistence(timeout: 5))
        let toast = app.staticTexts["Event created successfully"]
        XCTAssertTrue(toast.isHittable, "Saving must leave the existing success feedback visible")
        if isDuoSimulator {
            XCTAssertLessThan(toast.frame.maxY, addEvent.frame.minY, "The toast must clear the bottom Add Event action")
        }
        attach("Header creation success")
        relaunch(profile: "empty")
        XCTAssertTrue(card("Persistent header event").waitForExistence(timeout: 10))
        XCTAssertEqual(list.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete '")).count, 1)
    }

    func testSelectionCancelAndDeleteConfirmationPreserveEvents() {
        launch(profile: "typical")
        XCTAssertTrue(card("Coffee and a good book").waitForExistence(timeout: 10))
        tapEdge(app.buttons["Select"])
        XCTAssertTrue(addEvent.isHittable)
        XCTAssertTrue(app.staticTexts["0 selected"].exists)
        app.staticTexts["Coffee and a good book"].tap()
        app.buttons["Trash"].tap()
        XCTAssertTrue(app.alerts.buttons["Delete"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["1 selected"].exists)
        attach("Header selection")
        tapEdge(app.buttons["Cancel"])
        XCTAssertTrue(card("Coffee and a good book").exists)
        XCTAssertTrue(addEvent.isHittable)
        tapEdge(app.buttons["Select"])
        XCTAssertTrue(app.staticTexts["0 selected"].exists)
        XCTAssertFalse(app.buttons["Trash"].isEnabled)
        tapEdge(app.buttons["Cancel"])
        relaunch(profile: "typical")
        XCTAssertTrue(card("Coffee and a good book").waitForExistence(timeout: 10))
    }

    func testCreationAvailableInBothTabsIncludingEmptyLists() {
        for profile in ["empty", "archive-heavy"] {
            launch(profile: profile)
            XCTAssertTrue(addEvent.waitForExistence(timeout: 10))
            if profile == "empty" {
                XCTAssertFalse(app.buttons["Select"].exists)
                tapEdge(addEvent)
                fillDraftAndClose()
                relaunch(profile: profile)
                XCTAssertTrue(addEvent.waitForExistence(timeout: 10))
                XCTAssertFalse(card("Cancelled header draft").exists)
                XCTAssertFalse(app.buttons["Select"].exists)
            }
            app.buttons["Past"].tap()
            XCTAssertTrue(addEvent.isHittable)
            XCTAssertTrue(titleButton.isHittable)
            if profile == "empty" { XCTAssertFalse(app.buttons["Select"].exists) }
            attach("\(profile) Past header")
            app.buttons["Future"].tap()
            XCTAssertTrue(addEvent.isHittable)
        }
    }

    func testHeaderControlsRemainReachableAtAccessibilityTextSizes() {
        launch(profile: "archive-heavy", largeText: true)
        XCTAssertTrue(addEvent.waitForExistence(timeout: 10))
        XCTAssertTrue(titleButton.label.contains("Forward"))
        tapEdge(titleButton)
        tapEdge(addEvent)
        XCTAssertTrue(app.textFields["event-creation-name"].waitForExistence(timeout: 5))
        closeCreation()
        tapEdge(app.buttons["Select"])
        XCTAssertTrue(app.staticTexts["0 selected"].exists)
        XCTAssertTrue(addEvent.isHittable)
        for button in [app.buttons["Cancel"], app.buttons["Trash"], addEvent, titleButton] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        tapEdge(addEvent)
        closeCreation()
        XCTAssertTrue(app.staticTexts["0 selected"].exists)
        attach("Accessibility selection header")
        tapEdge(app.buttons["Cancel"])
        app.buttons["Past"].tap()
        XCTAssertTrue(addEvent.isHittable)
        let firstPast = app.staticTexts["Archived memory 1"]
        XCTAssertTrue(firstPast.isHittable)
        for _ in 0..<3 { list.swipeUp() }
        XCTAssertFalse(firstPast.isHittable)
        tapEdge(titleButton)
        let returnedToTop = NSPredicate { _, _ in firstPast.isHittable }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: returnedToTop, object: nil)], timeout: 5),
                       .completed, "The title must scroll the active Past list")
        tapEdge(app.buttons["Select"])
        XCTAssertTrue(app.buttons["Cancel"].isHittable)
        attach("Accessibility Past selection header")
        tapEdge(app.buttons["Cancel"])
        XCTAssertTrue(app.buttons["Select"].exists)
    }

    func testInlineAddTracksFirstCreationAndLastFutureDeletion() {
        launch(profile: "empty")
        let inline = app.buttons["inline-add-event"]
        XCTAssertTrue(inline.waitForExistence(timeout: 10))
        XCTAssertTrue(addEvent.isHittable)
        attach("Empty Future with both Add controls")
        tapEdge(inline)
        let name = app.textFields["event-creation-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("First future event")
        dismissKeyboard()
        app.buttons["Create Event"].tap()
        XCTAssertTrue(card("First future event").waitForExistence(timeout: 5))
        XCTAssertFalse(inline.exists)
        XCTAssertTrue(addEvent.isHittable)
        attach("Populated Future with persistent Add")
        app.buttons["Delete First future event"].tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(inline.waitForExistence(timeout: 5))
    }

    func testFutureEmptyWithPastEventsAndSelectionCreationPreserveContext() {
        launch(profile: "archive-heavy")
        XCTAssertTrue(card("Next adventure").waitForExistence(timeout: 10))
        app.buttons["Delete Next adventure"].tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["inline-add-event"].waitForExistence(timeout: 5))
        app.buttons["Past"].tap()
        XCTAssertFalse(app.buttons["inline-add-event"].exists)
        tapEdge(app.buttons["Select"])
        app.staticTexts["Archived memory 1"].tap()
        XCTAssertTrue(app.staticTexts["1 selected"].exists)
        attach("Past selection with persistent Add")
        tapEdge(addEvent)
        fillDraftAndClose()
        XCTAssertTrue(app.staticTexts["1 selected"].exists)
        XCTAssertTrue(app.buttons["Trash"].isEnabled)
        tapEdge(addEvent)
        let name = app.textFields["event-creation-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Created from Past")
        dismissKeyboard()
        app.buttons["Create Event"].tap()
        XCTAssertTrue(app.staticTexts["1 selected"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Archived memory 1"].exists)
        tapEdge(app.buttons["Cancel"])
        app.buttons["Future"].tap()
        XCTAssertTrue(card("Created from Past").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["inline-add-event"].exists)
    }

    private func assertCanCancelDraft(at event: XCUIElement) {
        XCTAssertTrue(event.isHittable)
        let before = event.frame.minY
        XCTAssertTrue(addEvent.isHittable, "Add must remain reachable at every list position")
        tapEdge(addEvent)
        fillDraftAndClose()
        XCTAssertTrue(event.isHittable)
        XCTAssertEqual(event.frame.minY, before, accuracy: 3, "Cancel must preserve browsing position")
    }

    private func fillDraftAndClose() {
        let field = app.textFields["event-creation-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Cancelled header draft")
        dismissKeyboard()
        closeCreation()
    }

    private func closeCreation() {
        let close = app.buttons["cancel-event-creation"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertTrue(app.textFields["event-creation-name"].waitForNonExistence(timeout: 5))
    }

    private func tapEdge(_ button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(button.frame.width, 44)
        XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        // Exercise the touch area directly; XCUI can retain stale hittability after overlay dismissal.
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap()
    }

    private func dismissKeyboard() {
        app.buttons["Hide Keyboard"].tap()
    }

    private func visibleCard() -> XCUIElement {
        let cards = list.buttons.matching(NSPredicate(format: "label CONTAINS 'Busy event' AND NOT label BEGINSWITH 'Delete '")).allElementsBoundByIndex
        let chosen = cards.first { list.frame.contains($0.frame) && $0.isHittable } ?? cards[0]
        return list.buttons.matching(NSPredicate(format: "label == %@", chosen.label)).firstMatch
    }

    private func card(_ title: String) -> XCUIElement {
        list.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label BEGINSWITH 'Delete '", title)).firstMatch
    }

    private func launch(profile: String, largeText: Bool = false) {
        app.terminate()
        app.launchArguments = ["--sample-data", "--sample-profile", profile, "--reset-sample-data"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
    }

    private func relaunch(profile: String) {
        app.terminate()
        app.launchArguments = ["--sample-data", "--sample-profile", profile]
        app.launch()
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
