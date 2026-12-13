#if DEBUG && targetEnvironment(simulator)
import XCTest

@MainActor
final class PersistentHeaderUITests: XCTestCase {
    private let app = XCUIApplication()
    private var list: XCUIElement { app.scrollViews.firstMatch }
    private var addEvent: XCUIElement { app.buttons["persistent-add-event"] }
    private var duoSelect: XCUIElement { app.buttons["duo-select-events"] }
    private var titleButton: XCUIElement { app.buttons["Scroll to top"] }
    private var isDuoSimulator: Bool { ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4" }

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { app.terminate() }

    func testUnfoldedPortraitHomeTitleSitsAboveTheTabs() throws {
        try assertUnfoldedPortraitHomeTitle(largeText: false)
    }

    func testUnfoldedPortraitHomeTitleSitsAboveTheTabsAtLargestTextSize() throws {
        try assertUnfoldedPortraitHomeTitle(largeText: true)
    }

    private func assertUnfoldedPortraitHomeTitle(largeText: Bool) throws {
        try XCTSkipUnless(isDuoSimulator)
        XCUIDevice.shared.orientation = .portrait
        let textSize = largeText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        app.launchArguments = [
            "--storage-test-run", UUID().uuidString,
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-AppleTextDirection", "NO", "-NSForceRightToLeftWritingDirection", "NO",
            "-UIPreferredContentSizeCategoryName", textSize
        ]
        app.launch()
        XCTAssertTrue(titleButton.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        try XCTSkipUnless(window.width >= 500 && window.height > window.width,
                          "Open the Duo's inner display in portrait before running this test.")

        let future = app.buttons["Future"]
        let past = app.buttons["Past"]
        let title = titleButton.frame
        let futureFrame = future.frame
        let pastFrame = past.frame
        let geometry = XCTAttachment(string: "\(textSize) title: \(title), Future: \(futureFrame), Past: \(pastFrame), list: \(list.frame)")
        geometry.name = "Duo portrait title and tab frames"
        geometry.lifetime = .keepAlways
        add(geometry)

        for tab in [past, future] {
            tab.tap()
            XCTAssertTrue(tab.isSelected)
            XCTAssertEqual(titleButton.frame, title)
            XCTAssertEqual(future.frame, futureFrame)
            XCTAssertEqual(past.frame, pastFrame)
        }

        XCTAssertTrue(titleButton.isHittable)
        XCTAssertTrue(window.contains(title))
        XCTAssertGreaterThanOrEqual(title.width, 44)
        XCTAssertGreaterThanOrEqual(title.height, 44)
        XCTAssertLessThan(title.midX, window.midX)
        XCTAssertLessThanOrEqual(title.maxY, min(futureFrame.minY, pastFrame.minY) + 1,
                                "Forward should be above the tab row")
        XCTAssertLessThanOrEqual(min(futureFrame.minY, pastFrame.minY) - title.maxY, 13,
                                 "A raised title should not leave an empty row above the tabs")
    }

    func testUnfoldedPortraitHomeHeaderKeepsListsNearTheTop() throws {
        try XCTSkipUnless(isDuoSimulator)
        var standardAlignments: [(tab: String, titleY: CGFloat, tabY: CGFloat)] = []
        var cardGaps: [(configuration: String, gap: CGFloat)] = []

        for largeText in [false, true] {
            launch(profile: "typical", largeText: largeText)
            XCTAssertTrue(titleButton.waitForExistence(timeout: 5))
            let window = app.windows.firstMatch.frame
            try XCTSkipUnless(window.width >= 500 && window.height > window.width,
                              "Open the Duo's inner display in portrait before running this test.")

            for (tab, firstTitle) in [("Future", "Coffee and a good book"), ("Past", "Board game night")] {
                app.buttons[tab].tap()
                let first = card(firstTitle)
                XCTAssertTrue(first.waitForExistence(timeout: 5))
                let controls = [titleButton, app.buttons["Future"], app.buttons["Past"]]
                let frames = controls.map(\.frame)
                let firstFrame = first.frame
                let headerBottom = frames.map(\.maxY).max() ?? window.minY
                let statusBar = app.statusBars.firstMatch
                let statusBarBottom = statusBar.exists && !statusBar.frame.isEmpty ? statusBar.frame.maxY : nil
                let configuration = "Duo \(tab), \(largeText ? "largest" : "standard") text"

                attach(configuration)
                let measurements = XCTAttachment(string: """
                    window: \(window)
                    status bar bottom: \(statusBarBottom.map { String(describing: $0) } ?? "unavailable")
                    title: \(frames[0])
                    Future: \(frames[1])
                    Past: \(frames[2])
                    first card: \(firstFrame)
                    first card offset from status bar: \(statusBarBottom.map { String(describing: firstFrame.minY - $0) } ?? "unavailable")
                    """)
                measurements.name = "\(configuration) frames"
                measurements.lifetime = .keepAlways
                add(measurements)

                XCTAssertTrue(app.buttons[tab].isSelected)
                for (index, control) in controls.enumerated() {
                    let frame = frames[index]
                    XCTAssertTrue(control.isHittable, "\(configuration) \(control.label) at \(frame)")
                    XCTAssertTrue(window.contains(frame))
                    XCTAssertGreaterThanOrEqual(frame.width, 44 - 0.001)
                    XCTAssertGreaterThanOrEqual(frame.height, 44 - 0.001)
                    if let statusBarBottom {
                        XCTAssertGreaterThanOrEqual(frame.minY, statusBarBottom - 1)
                    }
                    for other in frames.dropFirst(index + 1) {
                        XCTAssertTrue(frame.intersection(other).isEmpty)
                    }
                }
                XCTAssertTrue(first.isHittable)
                XCTAssertTrue(window.contains(firstFrame))
                XCTAssertTrue(list.frame.contains(firstFrame))
                if !largeText {
                    standardAlignments.append((tab, titleButton.frame.midY, app.buttons[tab].frame.midY))
                }
                cardGaps.append((configuration, firstFrame.minY - headerBottom))
            }
        }

        for (tab, titleY, tabY) in standardAlignments {
            XCTAssertEqual(titleY, tabY, accuracy: 1, "\(tab) should share a row with Forward")
        }
        for (configuration, gap) in cardGaps {
            XCTAssertGreaterThanOrEqual(gap, 0, configuration)
            XCTAssertLessThanOrEqual(gap, 12, configuration)
        }
    }

    func testDuoToolbarKeepsBothActionsClearAtTheEndOfEachList() throws {
        try XCTSkipUnless(isDuoSimulator)
        for largeText in [false, true] {
            launch(profile: "busy", largeText: largeText)
            for (tab, firstTitle, lastTitle) in [
                ("Future", "Busy event 101", "Busy event 300"),
                ("Past", "Busy event 100", "Busy event 1")
            ] {
                app.buttons[tab].tap()
                XCTAssertTrue(addEvent.waitForExistence(timeout: 5))
                XCTAssertTrue(duoSelect.waitForExistence(timeout: 5))
                XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Add Event")).count, 1)
                XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Select")).count, 1)
                XCTAssertTrue(addEvent.isHittable)
                XCTAssertTrue(duoSelect.isHittable)

                let addFrame = addEvent.frame
                let selectFrame = duoSelect.frame
                for frame in [addFrame, selectFrame] {
                    XCTAssertGreaterThanOrEqual(frame.width, 44 - 0.001)
                    XCTAssertGreaterThanOrEqual(frame.height, 44 - 0.001)
                    XCTAssertTrue(app.frame.contains(frame))
                }
                XCTAssertEqual(addFrame.midX, selectFrame.midX, accuracy: 1)
                XCTAssertLessThanOrEqual(addFrame.maxY, selectFrame.minY)
                XCTAssertGreaterThan(selectFrame.midY, list.frame.midY)
                XCTAssertGreaterThan(selectFrame.midX, app.frame.midX)

                let firstCards = cards(titled: firstTitle)
                let first = firstCards.firstMatch
                XCTAssertTrue(first.waitForExistence(timeout: 5))
                XCTAssertEqual(firstCards.count, 1)
                XCTAssertLessThanOrEqual(first.frame.maxX, min(addFrame.minX, selectFrame.minX))

                let lastCards = cards(titled: lastTitle)
                let last = lastCards.firstMatch
                for _ in 0..<80 {
                    if last.exists && last.isHittable && list.frame.contains(last.frame) { break }
                    list.swipeUp(velocity: .fast)
                }
                XCTAssertEqual(lastCards.count, 1)
                XCTAssertTrue(last.isHittable)
                XCTAssertTrue(list.frame.contains(last.frame))
                XCTAssertLessThanOrEqual(last.frame.maxX, min(addFrame.minX, selectFrame.minX))
                XCTAssertEqual(addEvent.frame, addFrame)
                XCTAssertEqual(duoSelect.frame, selectFrame)

                attach("Duo \(tab) toolbar at the end, largest text: \(largeText)")
            }
        }
    }

    func testUnfoldedLandscapeGutterScrollsBothEventLists() throws {
        try XCTSkipUnless(isDuoSimulator)
        let device = XCUIDevice.shared
        let originalOrientation = device.orientation
        defer { device.orientation = originalOrientation }

        launch(profile: "busy")
        device.orientation = .landscapeLeft
        XCTAssertTrue(addEvent.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch
        try XCTSkipUnless(window.frame.width >= 500 && window.frame.height >= 500 && window.frame.width > window.frame.height,
                          "Open the Duo's inner display before running this test.")

        for (tab, firstTitle, secondTitle) in [
            ("Future", "Busy event 101", "Busy event 102"),
            ("Past", "Busy event 100", "Busy event 99")
        ] {
            app.buttons[tab].tap()
            let first = card(firstTitle)
            XCTAssertTrue(first.waitForExistence(timeout: 5))
            let initialY = first.frame.minY
            let cardFrame = first.frame
            let cardStart = coordinate(in: window, x: cardFrame.midX, y: cardFrame.midY)
            drag(from: cardStart, to: cardStart.withOffset(CGVector(dx: 0, dy: -100)))
            XCTAssertTrue(!first.exists || first.frame.minY < initialY - 30, "\(tab) should scroll from a card")
            titleButton.tap()
            XCTAssertTrue(first.waitForExistence(timeout: 5))
            XCTAssertEqual(first.frame.minY, initialY, accuracy: 3)
            attach("\(tab) before right gutter swipe")

            let toolbarLeft = min(addEvent.frame.minX, duoSelect.frame.minX)
            let gutterWidth = toolbarLeft - cardFrame.maxX
            XCTAssertGreaterThan(gutterWidth, 0, "Leave a blank gap between the card and the toolbar")
            let geometry = XCTAttachment(string: "\(tab) card right edge: \(cardFrame.maxX), toolbar left edge: \(toolbarLeft), gap: \(gutterWidth) points")
            geometry.name = "\(tab) right gutter measurement"
            geometry.lifetime = .keepAlways
            add(geometry)
            let gutterX = cardFrame.maxX + gutterWidth / 2
            let lowerY = addEvent.frame.minY - 12
            let upperY = lowerY - 120
            XCTAssertGreaterThan(upperY, cardFrame.minY)
            let gutterBottom = coordinate(in: window, x: gutterX, y: lowerY)
            let gutterTop = coordinate(in: window, x: gutterX, y: upperY)
            drag(from: gutterBottom, to: gutterTop)
            XCTAssertTrue(!first.exists || first.frame.minY < initialY - 30, "\(tab) should scroll up from the right gutter")
            attach("\(tab) after right gutter swipe")

            let second = card(secondTitle)
            XCTAssertTrue(second.isHittable)
            let scrolledY = second.frame.minY
            let reverseX = toolbarLeft - gutterWidth / 4
            let reverseStart = coordinate(in: window, x: reverseX, y: upperY)
            drag(from: reverseStart, to: reverseStart.withOffset(CGVector(dx: 0, dy: lowerY - upperY)))
            XCTAssertTrue(second.isHittable)
            XCTAssertGreaterThan(second.frame.minY, scrolledY + 30, "\(tab) should scroll down from the right gutter")
            XCTAssertTrue(app.buttons[tab].isSelected)
            XCTAssertFalse(app.textFields["event-creation-name"].exists)
            XCTAssertEqual(titleButton.label, "Forward, scroll to top")

            second.tap()
            let back = app.buttons["Back"]
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            back.tap()
            XCTAssertTrue(app.buttons[tab].isSelected)
        }

        tapEdge(addEvent)
        XCTAssertTrue(app.textFields["event-creation-name"].waitForExistence(timeout: 5))
        closeCreation()
        tapEdge(duoSelect)
        app.assertSelectionCount(0)
    }

    func testFoldedDuoToolbarUsesThePhysicalRightCorner() throws {
        try XCTSkipUnless(isDuoSimulator)
        launch(profile: "typical")
        XCTAssertTrue(addEvent.waitForExistence(timeout: 5))
        let display = app.windows.firstMatch.frame
        try XCTSkipUnless(display.width < 500, "This check requires the folded outer display.")

        for (tab, title) in [("Future", "Coffee and a good book"), ("Past", "Board game night")] {
            app.buttons[tab].tap()
            XCTAssertTrue(duoSelect.isHittable)
            for button in [addEvent, duoSelect] {
                let margin = display.maxX - button.frame.maxX
                XCTAssertGreaterThanOrEqual(margin, 0)
                XCTAssertLessThanOrEqual(margin, 20, "Keep the action close to the physical right edge")
                XCTAssertTrue(display.contains(button.frame))
            }
            let firstCard = card(title)
            XCTAssertTrue(firstCard.waitForExistence(timeout: 5))
            XCTAssertLessThanOrEqual(firstCard.frame.maxX, addEvent.frame.minX)
        }

        addEvent.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["event-creation-name"].waitForExistence(timeout: 5))
        closeCreation()
        XCTAssertTrue(app.buttons["Past"].isSelected)
        duoSelect.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        app.assertSelectionCount(0)
    }

    func testUnfoldedLandscapeDuoToolbarUsesThePhysicalRightCorner() throws {
        try XCTSkipUnless(isDuoSimulator)
        let previousOrientation = XCUIDevice.shared.orientation
        defer { XCUIDevice.shared.orientation = previousOrientation }
        XCUIDevice.shared.orientation = .landscapeLeft
        launch(profile: "typical")
        XCTAssertTrue(addEvent.waitForExistence(timeout: 5))
        let display = app.windows.firstMatch.frame
        try XCTSkipUnless(display.width > display.height && display.height >= 500,
                          "Open the Duo's inner display before running this test.")

        let tabs = [
            ("Future", "Coffee and a good book", "Stargazing picnic"),
            ("Past", "Board game night", "Lakeside sketching afternoon")
        ]
        var firstRowFrame: CGRect?
        for (tab, title, nextTitle) in tabs {
            app.buttons[tab].tap()
            let firstCard = card(title)
            let nextCard = card(nextTitle)
            XCTAssertTrue(firstCard.waitForExistence(timeout: 5))
            XCTAssertTrue(nextCard.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons[tab].isSelected)
            XCTAssertTrue(duoSelect.waitForExistence(timeout: 5))
            attach("Unfolded landscape \(tab) toolbar")

            let rowFrame = firstCard.frame
            let selectFrame = duoSelect.frame
            let measurements = XCTAttachment(string: """
                Display: \(display)
                Title: \(titleButton.frame)
                First card: \(rowFrame)
                Second card: \(nextCard.frame)
                Add: \(addEvent.frame)
                Select: \(selectFrame)
                """)
            measurements.name = "Unfolded landscape \(tab) frames"
            measurements.lifetime = .keepAlways
            add(measurements)

            for button in [addEvent, duoSelect] {
                let frame = button.frame
                let margin = display.maxX - frame.maxX
                XCTAssertTrue(display.contains(frame))
                XCTAssertTrue(button.isHittable)
                XCTAssertGreaterThanOrEqual(frame.width, 44)
                XCTAssertGreaterThanOrEqual(frame.height, 44)
                XCTAssertGreaterThanOrEqual(margin, 10, "Keep clearance from the right edge")
                XCTAssertLessThanOrEqual(margin, 24, "Keep the action close to the physical right edge")
            }
            XCTAssertEqual(addEvent.frame.midX, selectFrame.midX, accuracy: 1)
            XCTAssertLessThanOrEqual(addEvent.frame.maxY, selectFrame.minY)
            XCTAssertTrue((10...48).contains(display.maxY - selectFrame.maxY))
            let gap = selectFrame.minX - rowFrame.maxX
            XCTAssertGreaterThanOrEqual(gap, 12, "Leave separation between a card and the toolbar")
            XCTAssertLessThanOrEqual(gap, 36, "Use the space recovered by moving the toolbar")
            XCTAssertEqual(rowFrame.minX, nextCard.frame.minX, accuracy: 1)
            XCTAssertEqual(rowFrame.maxX, nextCard.frame.maxX, accuracy: 1)
            if let firstRowFrame {
                XCTAssertEqual(rowFrame.minX, firstRowFrame.minX, accuracy: 1)
                XCTAssertEqual(rowFrame.maxX, firstRowFrame.maxX, accuracy: 1)
            } else {
                firstRowFrame = rowFrame
            }

            let delete = list.buttons["Delete \(title)"]
            XCTAssertTrue(delete.isHittable)
            XCTAssertLessThanOrEqual(delete.frame.maxX, rowFrame.maxX)
            delete.tap()
            XCTAssertTrue(app.alerts.buttons["Delete"].waitForExistence(timeout: 5))
            app.alerts.buttons["Cancel"].tap()
            XCTAssertTrue(firstCard.isHittable)

            let rightSide = CGVector(dx: 0.9, dy: 0.5)
            addEvent.coordinate(withNormalizedOffset: rightSide).tap()
            XCTAssertTrue(app.textFields["event-creation-name"].waitForExistence(timeout: 5))
            closeCreation()
            XCTAssertTrue(app.buttons[tab].isSelected)
            duoSelect.coordinate(withNormalizedOffset: rightSide).tap()
            app.assertSelectionCount(0)
            app.staticTexts[title].tap()
            app.assertSelectionCount(1)
            app.buttons["Cancel"].tap()
            XCTAssertTrue(duoSelect.waitForExistence(timeout: 5))
        }
    }

    func testDuoSelectionTitleAndScrollInPortrait() throws {
        try XCTSkipUnless(isDuoSimulator)
        XCUIDevice.shared.orientation = .portrait
        try assertDuoSelectionTitleAndScroll(landscape: false)
    }

    func testDuoSelectionTitleAndScrollInLandscape() throws {
        try XCTSkipUnless(isDuoSimulator)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        try assertDuoSelectionTitleAndScroll(landscape: true)
    }

    private func assertDuoSelectionTitleAndScroll(landscape: Bool) throws {
        launch(profile: "busy")
        XCTAssertTrue(titleButton.waitForExistence(timeout: 5))
        let display = app.windows.firstMatch.frame
        try XCTSkipUnless((display.width > display.height) == landscape,
                          "The active display did not rotate to the requested orientation: \(display)")
        for (tab, first, second) in [("Future", "Busy event 101", "Busy event 102"),
                                     ("Past", "Busy event 100", "Busy event 99")] {
            app.buttons[tab].tap()
            XCTAssertTrue(card(first).waitForExistence(timeout: 5))
            let controls = [titleButton, app.buttons["Future"], app.buttons["Past"], list]
            let baseline = controls.map(\.frame)
            let firstFrame = card(first).frame
            XCTAssertEqual(titleButton.label, "Forward, scroll to top")
            duoSelect.tap()
            app.assertSelectionCount(0)
            XCTAssertEqual(controls.map(\.frame), baseline)
            XCTAssertTrue(titleButton.isHittable)
            let selected = list.staticTexts[first]
            let next = list.staticTexts[second]
            let top = selected.frame.minY
            selected.tap()
            app.assertSelectionCount(1)
            if !next.isHittable { list.swipeUp(velocity: .slow) }
            next.tap()
            app.assertSelectionCount(2)
            XCTAssertEqual(controls.map(\.frame), baseline)
            attach("\(tab) two selected")
            next.tap()
            app.assertSelectionCount(1)
            list.swipeUp()
            XCTAssertFalse(selected.isHittable)
            titleButton.tap()
            XCTAssertTrue(selected.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertEqual(selected.frame.minY, top, accuracy: 2)
            app.assertSelectionCount(1)
            app.buttons["Cancel"].tap()
            XCTAssertEqual(titleButton.label, "Forward, scroll to top")
            XCTAssertEqual(controls.map(\.frame), baseline)
            XCTAssertEqual(card(first).frame, firstFrame)
        }
    }

    func testFoldedDuoSelectionToolbarInBothLists() throws {
        try XCTSkipUnless(isDuoSimulator)
        XCUIDevice.shared.orientation = .portrait
        launch(profile: "typical")
        let display = app.windows.firstMatch.frame
        try XCTSkipUnless(display.width < 500, "Close the Duo to test the outer display.")
        assertDuoSelectionToolbarInBothLists(pose: "Folded")
    }

    func testUnfoldedPortraitDuoSelectionToolbarInBothLists() throws {
        try XCTSkipUnless(isDuoSimulator)
        XCUIDevice.shared.orientation = .portrait
        launch(profile: "typical")
        let display = app.windows.firstMatch.frame
        try XCTSkipUnless(display.width >= 500 && display.height > display.width,
                          "Open the Duo to test the inner display in portrait.")
        assertDuoSelectionToolbarInBothLists(pose: "Unfolded portrait")
    }

    func testUnfoldedLandscapeDuoSelectionToolbarInBothLists() throws {
        try XCTSkipUnless(isDuoSimulator)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        launch(profile: "typical")
        let display = app.windows.firstMatch.frame
        try XCTSkipUnless(display.height >= 500 && display.width > display.height,
                          "Open the Duo to test the inner display in landscape.")
        assertDuoSelectionToolbarInBothLists(pose: "Unfolded landscape")
    }

    private func assertDuoSelectionToolbarInBothLists(pose: String) {
        let cancel = app.buttons["Cancel"]
        let trash = app.buttons["Trash"]
        let display = app.windows.firstMatch.frame

        for (tab, title) in [
            ("Future", "Coffee and a good book"),
            ("Past", "Board game night")
        ] {
            app.buttons[tab].tap()
            let event = card(title)
            XCTAssertTrue(event.waitForExistence(timeout: 5))
            let cardFrame = event.frame
            let listFrame = list.frame
            let addFrame = addEvent.frame
            let selectFrame = duoSelect.frame

            tapEdge(duoSelect)
            app.assertSelectionCount(0)
            XCTAssertEqual(list.frame, listFrame)
            XCTAssertFalse(addEvent.exists, "Cancel replaces Add in the Duo toolbar")
            XCTAssertFalse(duoSelect.exists)
            for label in ["Cancel", "Trash"] {
                XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", label)).count, 1)
            }
            XCTAssertTrue(cancel.isHittable)
            XCTAssertFalse(trash.isEnabled)
            XCTAssertEqual(cancel.frame, addFrame)
            XCTAssertEqual(trash.frame, selectFrame)
            XCTAssertLessThanOrEqual(cancel.frame.maxY, trash.frame.minY)
            for button in [cancel, trash] {
                XCTAssertGreaterThanOrEqual(button.frame.width, 44)
                XCTAssertGreaterThanOrEqual(button.frame.height, 44)
                XCTAssertTrue(display.contains(button.frame))
                XCTAssertLessThanOrEqual(cardFrame.maxX, button.frame.minX)
            }
            app.staticTexts[title].tap()
            app.assertSelectionCount(1)
            XCTAssertTrue(trash.isEnabled)
            XCTAssertTrue(trash.isHittable)
            XCTAssertEqual(list.frame, listFrame)
            attach("\(pose) \(tab) one selected")

            tapEdge(cancel)
            XCTAssertTrue(addEvent.waitForExistence(timeout: 5))
            XCTAssertTrue(duoSelect.exists)
            XCTAssertEqual(event.frame, cardFrame)
            XCTAssertEqual(titleButton.label, "Forward, scroll to top")
        }
    }

    func testDuoSelectionCancelAndConfirmDelete() throws {
        try XCTSkipUnless(isDuoSimulator)
        XCUIDevice.shared.orientation = .portrait
        launch(profile: "typical")
        let title = "Coffee and a good book"
        let event = card(title)
        let survivor = card("Stargazing picnic")
        let trash = app.buttons["Trash"]
        let alert = app.alerts["Delete Event"]
        let message = alert.staticTexts["Delete 1 selected event(s)? This action cannot be undone."]
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        XCTAssertTrue(survivor.exists)

        tapEdge(duoSelect)
        app.assertSelectionCount(0)
        XCTAssertFalse(trash.isEnabled)
        trash.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        app.assertSelectionCount(0)
        XCTAssertFalse(alert.exists)

        app.staticTexts[title].tap()
        tapEdge(trash)
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        attach("Duo delete confirmation")
        alert.buttons["Cancel"].tap()
        app.assertSelectionCount(1)
        XCTAssertTrue(app.staticTexts[title].exists)

        app.staticTexts[title].tap()
        app.assertSelectionCount(0)
        XCTAssertFalse(trash.isEnabled)
        app.staticTexts[title].tap()
        app.assertSelectionCount(1)
        tapEdge(app.buttons["Cancel"])
        XCTAssertTrue(event.exists)
        tapEdge(duoSelect)
        app.assertSelectionCount(0)
        XCTAssertFalse(trash.isEnabled)

        app.staticTexts[title].tap()
        tapEdge(trash)
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        alert.buttons["Delete"].tap()
        XCTAssertTrue(duoSelect.waitForExistence(timeout: 5))
        XCTAssertFalse(event.exists)
        XCTAssertTrue(survivor.exists)
    }

    func testDuoEmptyListsKeepOneAddAndDisableSelect() throws {
        try XCTSkipUnless(isDuoSimulator)
        launch(profile: "empty")
        XCTAssertTrue(duoSelect.waitForExistence(timeout: 5))
        assertEmptyDuoList("No upcoming events yet")

        app.buttons["Past"].tap()
        assertEmptyDuoList("No past events yet")
        app.buttons["Future"].tap()

        tapEdge(addEvent)
        let name = app.textFields["event-creation-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("First future event")
        dismissKeyboard()
        app.buttons["Create Event"].tap()
        XCTAssertTrue(card("First future event").waitForExistence(timeout: 5))
        XCTAssertTrue(duoSelect.isEnabled)

        XCTAssertTrue(app.staticTexts["Event created successfully"].waitForNonExistence(timeout: 5))
        app.buttons["Delete First future event"].tap()
        app.alerts.buttons["Delete"].tap()
        assertEmptyDuoList("No upcoming events yet")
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

            let select = app.buttons["Select"]
            XCTAssertTrue(select.isEnabled)
            action.tap()
            let name = app.textFields["event-creation-name"]
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            XCTAssertFalse(select.isHittable, "The editor blocks Home actions")
            closeCreation()
            XCTAssertTrue(select.isEnabled)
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
            let emptyFuture = isDuoSimulator ? app.staticTexts["No upcoming events yet"] : app.buttons["inline-add-event"]
            let content = profile == "empty" ? emptyFuture : card("Next adventure")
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
        attach("Header creation success")
        relaunch(profile: "empty")
        XCTAssertTrue(card("Persistent header event").waitForExistence(timeout: 10))
        XCTAssertEqual(list.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete '")).count, 1)
    }

    func testSelectionCancelAndDeleteConfirmationPreserveEvents() {
        launch(profile: "typical")
        XCTAssertTrue(card("Coffee and a good book").waitForExistence(timeout: 10))
        tapEdge(app.buttons["Select"])
        XCTAssertEqual(addEvent.exists, !isDuoSimulator)
        app.assertSelectionCount(0)
        app.staticTexts["Coffee and a good book"].tap()
        app.buttons["Trash"].tap()
        XCTAssertTrue(app.alerts.buttons["Delete"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()
        app.assertSelectionCount(1)
        attach("Header selection")
        tapEdge(app.buttons["Cancel"])
        XCTAssertTrue(card("Coffee and a good book").exists)
        XCTAssertTrue(addEvent.isHittable)
        tapEdge(app.buttons["Select"])
        app.assertSelectionCount(0)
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
                assertSelectUnavailableOnEmptyList()
                tapEdge(addEvent)
                fillDraftAndClose()
                relaunch(profile: profile)
                XCTAssertTrue(addEvent.waitForExistence(timeout: 10))
                XCTAssertFalse(card("Cancelled header draft").exists)
                assertSelectUnavailableOnEmptyList()
            }
            app.buttons["Past"].tap()
            XCTAssertTrue(addEvent.isHittable)
            XCTAssertTrue(titleButton.isHittable)
            if profile == "empty" { assertSelectUnavailableOnEmptyList() }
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
        app.assertSelectionCount(0)
        XCTAssertEqual(addEvent.exists, !isDuoSimulator)
        let actions = [app.buttons["Cancel"], app.buttons["Trash"], titleButton]
        for button in isDuoSimulator ? actions : actions + [addEvent] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        if !isDuoSimulator {
            tapEdge(addEvent)
            closeCreation()
        }
        app.assertSelectionCount(0)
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

    func testInlineAddTracksFirstCreationAndLastFutureDeletion() throws {
        try XCTSkipIf(isDuoSimulator)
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

    func testStandardIPhoneCreationDuringPastSelectionPreservesContext() throws {
        try XCTSkipIf(isDuoSimulator)
        launch(profile: "archive-heavy")
        XCTAssertTrue(card("Next adventure").waitForExistence(timeout: 10))
        app.buttons["Delete Next adventure"].tap()
        app.alerts.buttons["Delete"].tap()
        let emptyFuture = app.buttons["inline-add-event"]
        XCTAssertTrue(emptyFuture.waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.buttons["Past"].isSelected)
        app.staticTexts["Archived memory 1"].tap()
        XCTAssertTrue(app.staticTexts["0 selected"].exists)
        XCTAssertFalse(app.buttons["Trash"].isEnabled)
        tapEdge(app.buttons["Cancel"])
        app.buttons["Future"].tap()
        XCTAssertTrue(card("Created from Past").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["inline-add-event"].exists)
    }

    private func assertEmptyDuoList(_ message: String) {
        XCTAssertTrue(app.staticTexts[message].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Add Event")).count, 1)
        XCTAssertFalse(app.buttons["inline-add-event"].exists)
        XCTAssertTrue(addEvent.isHittable)
        assertSelectUnavailableOnEmptyList()
    }

    private func assertSelectUnavailableOnEmptyList() {
        if isDuoSimulator {
            XCTAssertEqual(app.buttons.matching(identifier: "duo-select-events").count, 1)
            XCTAssertFalse(duoSelect.isEnabled)
        } else {
            XCTAssertFalse(app.buttons["Select"].exists)
        }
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

    private func coordinate(in window: XCUIElement, x: CGFloat, y: CGFloat) -> XCUICoordinate {
        let origin = window.frame.origin
        return window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x - origin.x, dy: y - origin.y))
    }

    private func drag(from start: XCUICoordinate, to end: XCUICoordinate) {
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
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

    private func cards(titled title: String) -> XCUIElementQuery {
        // SwiftUI joins the card's accessible fields with comma-space.
        return list.buttons.matching(NSPredicate(
            format: "(label == %@ OR label BEGINSWITH %@ OR label CONTAINS %@ OR label ENDSWITH %@) AND NOT label BEGINSWITH 'Delete '",
            title, "\(title), ", ", \(title), ", ", \(title)"
        ))
    }

    private func launch(profile: String, largeText: Bool = false) {
        app.terminate()
        let textSize = largeText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        app.launchArguments = [
            "--sample-data", "--sample-profile", profile, "--reset-sample-data",
            "-UIPreferredContentSizeCategoryName", textSize
        ]
        app.launch()
    }

    private func relaunch(profile: String) {
        app.terminate()
        app.launchArguments = ["--sample-data", "--sample-profile", profile]
        app.launch()
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.headerScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCUIApplication {
    func headerScreenshot() -> XCUIScreenshot {
        // On an open Duo, the default screenshot captures the inactive outer display.
        let window = windows.firstMatch.frame
        if ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4",
           min(window.width, window.height) >= 500, let inner = XCUIScreen.screens.dropFirst().first {
            return inner.screenshot()
        }
        return screenshot()
    }

    func assertSelectionCount(_ count: Int, file: StaticString = #filePath, line: UInt = #line) {
        let title = buttons["Scroll to top"]
        let row = staticTexts["\(count) selected"]
        if ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4" {
            let label = count == 0 ? "Select Events, 0 selected" : "\(count) selected"
            XCTAssertEqual(title.label, "\(label), scroll to top", file: file, line: line)
            XCTAssertFalse(row.exists, file: file, line: line)
        } else {
            XCTAssertTrue(row.waitForExistence(timeout: 5), file: file, line: line)
            XCTAssertEqual(title.label, "Forward, scroll to top", file: file, line: line)
        }
    }
}
#endif
