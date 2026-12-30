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
        XCTAssertTrue(wait(for: card, "label CONTAINS %@", "Total Balance, hidden"), card.label)
        XCTAssertFalse(card.label.contains("••••••"))
        XCTAssertFalse(card.label.contains("This month"))

        toggle.tap()
        XCTAssertTrue(wait(for: card, "NOT (label CONTAINS %@)", "hidden"), card.label)
        XCTAssertFalse(card.label.contains("••••••"))
        XCTAssertFalse(card.label.contains("hidden"))
        XCTAssertTrue(card.label.contains("Total Balance"))
    }

    private func wait(for element: XCUIElement, _ format: String, _ text: String) -> Bool {
        let predicate = NSPredicate(format: format, text)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }
}
