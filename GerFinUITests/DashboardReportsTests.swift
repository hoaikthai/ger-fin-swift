import XCTest

final class DashboardReportsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testViewReportsOpensReports() {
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

        XCTAssertTrue(app.navigationBars["Reports"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["reports.period.title"].exists)
    }
}
