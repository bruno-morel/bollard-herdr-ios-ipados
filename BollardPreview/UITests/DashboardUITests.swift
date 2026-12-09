import XCTest

final class DashboardUITests: XCTestCase {
    @MainActor func testConversationExpandsInPlaceAndFoldsAgain() {
        let app = XCUIApplication()
        app.launch()
        let marketing = app.buttons["bollard.marketing"]
        let work = app.buttons["bollard.work"]
        let composer = app.textFields["bollard.composer"]
        XCTAssertLessThanOrEqual(marketing.frame.maxY, work.frame.minY, "Stream headers overlap: \(marketing.frame), \(work.frame)")
        XCTAssertLessThan(work.frame.maxY, composer.frame.midY)
        marketing.tap()
        XCTAssertLessThan(marketing.frame.midY, composer.frame.midY)
        XCTAssertLessThan(composer.frame.midY, work.frame.minY)
        marketing.tap()
        XCTAssertFalse(composer.exists)
        let settings = app.buttons["bollard.connection"]
        XCTAssertTrue(settings.isHittable)
        settings.tap()
        XCTAssertTrue(app.buttons["Simulate disconnect"].isHittable)
        app.buttons["Simulate disconnect"].tap()
        XCTAssertTrue(work.isHittable)
        work.tap()
        XCTAssertTrue(composer.exists)
        XCTAssertLessThanOrEqual(marketing.frame.maxY, work.frame.minY)
    }

    @MainActor func testFoldedShortcutsOnlyUseTheSpaceBelowTheHeaders() {
        let app = XCUIApplication()
        app.launchArguments.append("-compact-inspector-test")
        app.launch()
        let work = app.buttons["bollard.work"]
        let add = app.buttons["bollard.folded.addStream"]
        let settings = app.buttons["bollard.folded.settings"]
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        XCTAssertFalse(add.exists)
        work.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 3))
        for (button, title) in [(add, "Add stream"), (settings, "Settings")] {
            XCTAssertTrue(button.isHittable)
            XCTAssertGreaterThanOrEqual(button.frame.minY, work.frame.maxY)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            button.tap()
            let destination = app.alerts[title]
            XCTAssertTrue(destination.waitForExistence(timeout: 3))
            destination.buttons["Done"].tap()
        }
        work.tap()
        XCTAssertFalse(add.exists)
        XCTAssertFalse(settings.exists)
        XCTAssertTrue(app.textFields["bollard.composer"].exists)
    }

    @MainActor func testStreamInfoOpensSwitchesSectionsAndCloses() {
        let app = XCUIApplication()
        app.launch()
        let agent = app.buttons["bollard.info.Agent"]
        let containers = app.buttons["bollard.info.Containers"]
        let branch = app.buttons["bollard.info.Branch"]
        if !agent.exists { app.buttons["bollard.work.info"].tap() }
        XCTAssertTrue(agent.isHittable)
        containers.tap()
        XCTAssertTrue(containers.isSelected)
        XCTAssertTrue(app.staticTexts["4/5 running"].exists)
        let viewportTop = containers.frame.maxY
        let viewportBottom = app.textFields["bollard.composer"].frame.minY
        for service in ["web", "postgres", "redis"] {
            let name = app.staticTexts[service]
            XCTAssertTrue(name.exists)
            XCTAssertGreaterThanOrEqual(name.frame.minY, viewportTop)
            XCTAssertLessThanOrEqual(name.frame.maxY, viewportBottom)
        }
        let copyPort = app.buttons.matching(NSPredicate(format: "label == %@ AND value == %@", "Copy address", "example.invalid:3000")).firstMatch
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", "Open in Browser", "http://example.invalid:3000")).firstMatch.isHittable)
        // Tap the visible card in place. An element tap can scroll the outer accordion.
        let point = copyPort.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.midX - app.frame.minX, dy: point.midY - app.frame.minY)).tap()
        let address = app.alerts["Sample port address"]
        XCTAssertTrue(address.staticTexts["example.invalid:3000"].waitForExistence(timeout: 3))
        address.buttons["OK"].tap()
        branch.tap()
        XCTAssertTrue(app.staticTexts["release-checks · Clean"].exists)
        agent.tap()
        XCTAssertTrue(agent.isSelected)
        XCTAssertTrue(app.staticTexts["Work · Idle"].exists)
        app.buttons["Close stream info"].tap()
        XCTAssertFalse(agent.exists)
        XCTAssertTrue(app.textFields["bollard.composer"].exists)
    }

    @MainActor func testDragInspectorAndRememberItsSizeWhenReopened() {
        checkInspectorResize(compact: false)
    }

    @MainActor func testDragCompactInspector() {
        checkInspectorResize(compact: true)
    }

    @MainActor func testInspectorFitsBetweenToolbarAndComposerWhileTyping() {
        let app = XCUIApplication()
        app.launch()
        let toggle = app.buttons["bollard.work.info"]
        let close = app.buttons["Close stream info"]
        if !close.exists { toggle.tap() }
        XCTAssertTrue(close.wait(for: \.isHittable, toEqual: true, timeout: 4))
        let header = app.buttons["bollard.work"]
        let send = app.buttons["bollard.send"]
        let composer = app.textFields["bollard.composer"]
        let bottomGrip = app.descendants(matching: .any)["bollard.info.resizeHeight"]
        func checkBounds() {
            XCTAssertLessThanOrEqual(header.frame.maxY, close.frame.minY + 1)
            XCTAssertLessThanOrEqual(toggle.frame.maxY, close.frame.minY + 1)
            XCTAssertLessThanOrEqual(close.frame.maxY, send.frame.minY + 1)
            if bottomGrip.exists {
                XCTAssertLessThanOrEqual(bottomGrip.frame.maxY, send.frame.minY + 1)
            }
            XCTAssertTrue(composer.isHittable)
        }
        checkBounds()
        composer.tap()
        composer.typeText("A draft with the information pane open")
        XCTAssertEqual(composer.value as? String, "A draft with the information pane open")
        checkBounds()
        close.tap()
        XCTAssertEqual(composer.value as? String, "A draft with the information pane open")
    }

    @MainActor private func checkInspectorResize(compact: Bool) {
        let app = XCUIApplication()
        if compact { app.launchArguments.append("-compact-inspector-test") }
        app.launch()
        func handle(_ name: String) -> XCUIElement {
            app.descendants(matching: .any)["bollard.info.resize" + name]
        }
        func drag(_ element: XCUIElement, dx: CGFloat, dy: CGFloat) {
            let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)))
        }
        let width = handle("Width")
        if !width.exists { app.buttons["bollard.work.info"].tap() }
        XCTAssertTrue(width.wait(for: \.isHittable, toEqual: true, timeout: 4))
        width.doubleTap()
        let before = width.frame.midX
        drag(width, dx: 40, dy: 0)
        let resized = width.frame.midX
        XCTAssertGreaterThan(resized, before + 15)
        let height = handle("Height")
        if compact { XCTAssertTrue(height.exists) }
        if height.exists {
            height.doubleTap()
            let bottom = height.frame.midY
            drag(height, dx: 0, dy: -40)
            XCTAssertLessThan(height.frame.midY, bottom - 15)
            height.doubleTap()
        }
        app.buttons["Close stream info"].tap()
        app.buttons["bollard.work.info"].tap()
        XCTAssertEqual(width.frame.midX, resized, accuracy: 2)
        width.doubleTap()
        XCTAssertEqual(width.frame.midX, before, accuracy: 2)
    }

    @MainActor func testOpenInspectorLeavesNeighborSelectableAndShowsOnlyItsStreamsBranch() {
        let app = XCUIApplication()
        app.launch()
        let work = app.buttons["bollard.work"]
        let marketing = app.buttons["bollard.marketing"]
        let branch = app.buttons["bollard.info.Branch"]
        marketing.tap()
        if !branch.exists { app.buttons["bollard.marketing.info"].tap() }
        branch.tap()
        XCTAssertTrue(app.staticTexts["launch-copy · 1 changed file"].exists)
        XCTAssertTrue(work.isHittable)
        // Tap directly underneath the inspector, on the folded stream's header.
        let point = CGVector(dx: branch.frame.midX - work.frame.minX, dy: work.frame.height / 2)
        work.coordinate(withNormalizedOffset: .zero).withOffset(point).tap()
        let workInfo = app.buttons["bollard.work.info"]
        guard workInfo.waitForExistence(timeout: 4) else {
            return XCTFail("Tapping the neighboring header did not expand release-checks")
        }
        if workInfo.label == "Show stream info" { workInfo.tap() }
        XCTAssertTrue(branch.waitForExistence(timeout: 4))
        branch.tap()
        XCTAssertTrue(app.staticTexts["release-checks · Clean"].exists)
        XCTAssertFalse(app.staticTexts["launch-copy · 1 changed file"].exists)
    }

    @MainActor func testAmberConversationOpensItsRequestWithOneTap() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertFalse(app.buttons["bollard.marketing.conversation"].exists)
        app.buttons["bollard.marketing"].tap()
        XCTAssertTrue(app.buttons["bollard.marketing.closeTool"].exists)
        XCTAssertTrue(app.staticTexts["Should the launch note lead with the new feature or the customer story?"].exists)
        XCTAssertTrue(app.buttons["bollard.work"].exists)
    }

    @MainActor func testConversationMenuReopensQuestionsAndReturnsToTheSameChat() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["bollard.marketing"].tap()
        app.buttons["bollard.marketing.closeTool"].tap()
        let menu = app.buttons["bollard.marketing.conversation"]
        menu.tap()
        app.buttons["bollard.marketing.show.Questions"].tap()
        let question = app.staticTexts["Should the launch note lead with the new feature or the customer story?"]
        XCTAssertTrue(question.exists)
        menu.tap()
        app.buttons["bollard.marketing.show.Conversation"].tap()
        XCTAssertFalse(app.buttons["bollard.marketing.closeTool"].exists)
        XCTAssertTrue(menu.exists)
    }

    @MainActor func testDockerOpensAboveItsOwnConversation() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["bollard.work.docker"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "GET /health 200")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["I found the existing release checklist."].exists)
        XCTAssertTrue(app.buttons["bollard.marketing"].exists)
        app.buttons["bollard.work.closeTool"].tap()
        XCTAssertFalse(app.buttons["bollard.work.closeTool"].exists)
        XCTAssertTrue(app.textFields["bollard.composer"].exists)
    }

    @MainActor func testAnswerMarketingWithoutLosingWorkDraft() {
        let app = XCUIApplication()
        app.launch()

        let work = app.buttons["bollard.work"]
        let marketing = app.buttons["bollard.marketing"]
        XCTAssertTrue(work.exists)
        XCTAssertTrue(marketing.exists)

        let composer = app.textFields["bollard.composer"]
        composer.tap()
        composer.typeText("Keep the release draft")
        XCTAssertEqual(composer.value as? String, "Keep the release draft")
        marketing.tap()
        composer.tap()
        composer.typeText("Lead with the customer story")
        app.buttons["bollard.connection"].tap()
        app.buttons["Simulate disconnect"].tap()
        XCTAssertFalse(app.buttons["bollard.send"].isEnabled)
        app.buttons["bollard.connection"].tap()
        app.buttons["Reconnect demo"].tap()
        XCTAssertEqual(composer.value as? String, "Lead with the customer story")
        app.buttons["bollard.send"].tap()
        XCTAssertTrue(app.staticTexts["Lead with the customer story"].exists)
        XCTAssertFalse(app.buttons["bollard.marketing.closeTool"].exists)
        XCTAssertTrue(composer.isHittable)
        work.tap()
        XCTAssertFalse(marketing.label.contains("Needs you"))
        let restoredDraft = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Keep the release draft"), object: composer)
        XCTAssertEqual(XCTWaiter.wait(for: [restoredDraft], timeout: 5), .completed, app.debugDescription)
    }
}
