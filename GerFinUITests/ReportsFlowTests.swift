import XCTest

final class ReportsFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testOpenReportsChangePeriodAndOpenCategory() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline", "-uiTestLargeData",
        ]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        let viewReports = app.buttons["dashboard.viewReports"]
        for _ in 0..<6 where !viewReports.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(viewReports.waitForExistence(timeout: 10))
        viewReports.tap()
        XCTAssertTrue(app.navigationBars["Reports"].waitForExistence(timeout: 5))

        let type = app.segmentedControls["reports.type"]
        XCTAssertTrue(type.waitForExistence(timeout: 5))
        type.buttons["Income"].tap()
        type.buttons["Spending"].tap()

        let title = app.buttons["reports.period.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let monthTitle = title.label
        app.buttons["reports.period.previous"].tap()
        XCTAssertNotEqual(title.label, monthTitle)
        app.buttons["reports.period.next"].tap()
        XCTAssertEqual(title.label, monthTitle)

        title.tap()
        let kind = app.segmentedControls["reports.sheet.kind"]
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        kind.buttons["Quarter"].tap()
        let options = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'reports.sheet.option.'"))
        XCTAssertTrue(options.firstMatch.waitForExistence(timeout: 5))
        let enabled = options.allElementsBoundByIndex.filter { $0.isEnabled }
        XCTAssertFalse(enabled.isEmpty)
        enabled.last!.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.label.hasPrefix("Q"), title.label)

        title.tap()
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        kind.buttons["Custom"].tap()
        let firstDay = app.buttons["reports.sheet.day.1"]
        XCTAssertTrue(firstDay.waitForExistence(timeout: 5))
        app.buttons["reports.sheet.previous"].tap()
        let days = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'reports.sheet.day.'"))
        let enabledDays = days.allElementsBoundByIndex.filter { $0.isEnabled }
        XCTAssertGreaterThanOrEqual(enabledDays.count, 2)
        enabledDays[0].tap()
        enabledDays[1].tap()
        let apply = app.buttons["reports.sheet.apply"]
        for _ in 0..<4 where !apply.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(apply.isEnabled)
        apply.tap()
        XCTAssertTrue(app.navigationBars["Reports"].waitForExistence(timeout: 5))
        XCTAssertFalse(kind.waitForExistence(timeout: 1))

        let subcategories = app.segmentedControls["reports.subcategories"]
        for _ in 0..<6 where !subcategories.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(subcategories.waitForExistence(timeout: 5))
        subcategories.buttons["Separate"].tap()

        let rows = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'reports.row.'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        rows.firstMatch.tap()

        let seeAll = app.buttons["reports.detail.seeAll"]
        for _ in 0..<6 where !seeAll.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(seeAll.waitForExistence(timeout: 5))
        seeAll.tap()

        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Reports"].waitForExistence(timeout: 5))
    }
}
