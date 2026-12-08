import XCTest

final class DashboardUITests: XCTestCase {
    @MainActor func testConversationExpandsInPlaceAndFoldsAgain() {
        let app = XCUIApplication()
        app.launch()
        let marketing = app.buttons["bollard.marketing"]
        let work = app.buttons["bollard.work"]
        let composer = app.textFields["bollard.composer"]
        XCTAssertLessThanOrEqual(marketing.frame.maxY, work.frame.minY)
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

    @MainActor func testStreamInfoOpensSwitchesSectionsAndCloses() {
        let app = XCUIApplication()
        app.launch()
        let picker = app.buttons["bollard.info.section"]
        if !picker.exists { app.buttons["bollard.work.info"].tap() }
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        app.buttons["Containers"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ":3000")).firstMatch.exists)
        picker.tap()
        app.buttons["Branch"].tap()
        XCTAssertTrue(app.staticTexts["release-checks · Clean"].exists)
        app.buttons["Close stream info"].tap()
        XCTAssertFalse(picker.exists)
        XCTAssertTrue(app.textFields["bollard.composer"].exists)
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
