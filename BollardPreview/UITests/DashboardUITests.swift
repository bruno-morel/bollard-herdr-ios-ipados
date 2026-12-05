import XCTest

final class DashboardUITests: XCTestCase {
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
        marketing.tap()
        composer.typeText("Lead with the customer story")
        app.buttons["bollard.connection"].tap()
        app.buttons["Simulate disconnect"].tap()
        XCTAssertFalse(app.buttons["bollard.send"].isEnabled)
        app.buttons["bollard.connection"].tap()
        app.buttons["Reconnect demo"].tap()
        XCTAssertEqual(composer.value as? String, "Lead with the customer story")
        app.buttons["bollard.send"].tap()
        XCTAssertTrue(app.staticTexts["Lead with the customer story"].exists)
        XCTAssertFalse(marketing.label.contains("Needs you"))
        work.tap()
        XCTAssertEqual(composer.value as? String, "Keep the release draft")
    }
}
