import XCTest

final class DashboardReportsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testViewReportsSaysComingSoon() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        let reports = app.buttons["dashboard.viewReports"]
        for _ in 0..<4 where !reports.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(reports.waitForExistence(timeout: 10))
        reports.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["Reports are coming soon."].exists)
        alert.buttons["OK"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }
}
