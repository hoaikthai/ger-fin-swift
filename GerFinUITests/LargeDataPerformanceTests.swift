import XCTest

final class LargeDataPerformanceTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(largeData: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn"] + (largeData ? ["-uiTestLargeData"] : [])
        app.launch()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 20))
        return app
    }

    @MainActor
    private func open(_ tab: String, in app: XCUIApplication) {
        app.tabBars.buttons[tab].tap()
        XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout: 10))
    }

    private var options: XCTMeasureOptions {
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        return options
    }

    @MainActor
    func testSwitchingEveryTab() {
        let app = launch()
        for tab in ["Transactions", "Budgets", "Accounts", "Dashboard"] { open(tab, in: app) }
        measure(metrics: [XCTClockMetric()], options: options) {
            for tab in ["Transactions", "Budgets", "Accounts", "Dashboard"] { open(tab, in: app) }
        }
    }

    @MainActor
    func testSwitchingEveryTabWithDemoData() {
        let app = launch(largeData: false)
        for tab in ["Transactions", "Budgets", "Accounts", "Dashboard"] { open(tab, in: app) }
        measure(metrics: [XCTClockMetric()], options: options) {
            for tab in ["Transactions", "Budgets", "Accounts", "Dashboard"] { open(tab, in: app) }
        }
    }

    @MainActor
    func testOpeningTheNewTransactionSheet() {
        let app = launch()
        let add = app.buttons["dashboard.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        measure(metrics: [XCTClockMetric()], options: options) {
            add.tap()
            XCTAssertTrue(app.buttons["transaction.save"].waitForExistence(timeout: 10))
            app.buttons["Cancel"].tap()
            XCTAssertTrue(add.waitForExistence(timeout: 10))
        }
    }

    @MainActor
    func testOpeningABudgetDetail() {
        let app = launch()
        open("Budgets", in: app)
        let row = app.buttons["budgets.row.bs-l-year"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        measure(metrics: [XCTClockMetric()], options: options) {
            row.tap()
            XCTAssertTrue(app.navigationBars.buttons["Budgets"].waitForExistence(timeout: 10))
            app.navigationBars.buttons["Budgets"].tap()
            XCTAssertTrue(row.waitForExistence(timeout: 10))
        }
    }
}
