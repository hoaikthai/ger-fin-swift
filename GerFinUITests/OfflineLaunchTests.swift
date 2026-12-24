import XCTest

final class OfflineLaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testOfflineLaunchShowsCachedDashboardBannerAndSpending() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["₫25,430,000"].waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Offline'")).firstMatch
                .waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["dashboard.spending"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Grocery Shopping"].exists)
    }
}
