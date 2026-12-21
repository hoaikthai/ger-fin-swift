import XCTest

final class SettingsFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        let menu = app.buttons["dashboard.accountMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        let settings = app.buttons["dashboard.settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testChangeSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        openSettings(app)

        let currency = app.buttons["settings.baseCurrency"]
        XCTAssertTrue(currency.waitForExistence(timeout: 5))
        XCTAssertEqual(currency.value as? String, "VND")
        currency.tap()
        let usd = app.buttons["USD"].firstMatch
        XCTAssertTrue(usd.waitForExistence(timeout: 5))
        usd.tap()

        let weekday = app.buttons["settings.firstWeekday"]
        XCTAssertTrue(weekday.waitForExistence(timeout: 5))
        weekday.tap()
        let monday = app.buttons["Monday"].firstMatch
        XCTAssertTrue(monday.waitForExistence(timeout: 5))
        monday.tap()

        XCTAssertEqual(app.buttons["settings.baseCurrency"].value as? String, "USD")
        XCTAssertEqual(app.buttons["settings.firstWeekday"].value as? String, "Monday")

        app.navigationBars["Settings"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 5))

        openSettings(app)
        XCTAssertTrue(app.buttons["settings.baseCurrency"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["settings.baseCurrency"].value as? String, "USD")
        XCTAssertEqual(app.buttons["settings.firstWeekday"].value as? String, "Monday")
    }
}
