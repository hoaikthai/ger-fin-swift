import XCTest

final class DashboardBalanceTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testBalanceCanBeHidden() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        let card = app.buttons["dashboard.balanceCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertFalse(card.label.contains("••••••"))
        XCTAssertTrue(card.label.contains("Total Balance"))

        let toggle = app.buttons["dashboard.toggleBalance"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        XCTAssertTrue(card.label.contains("••••••"))
        XCTAssertTrue(card.label.contains("Total Balance"))

        toggle.tap()
        XCTAssertFalse(card.label.contains("••••••"))
        XCTAssertTrue(card.label.contains("Total Balance"))
    }
}
