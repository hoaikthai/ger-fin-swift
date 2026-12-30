import XCTest

final class MoreFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testBalanceCardOpensAccountsOnMoreTab() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        let card = app.buttons["dashboard.balanceCard"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()

        XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["More"].isSelected)
        XCTAssertTrue(app.staticTexts["Main"].waitForExistence(timeout: 5))

        app.navigationBars["Accounts"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["more.accounts"].exists)
    }
}
