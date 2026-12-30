import XCTest

final class ImportFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(offline: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn"] + (offline ? ["-uiTestOffline"] : [])
        app.launch()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func openImport(_ app: XCUIApplication) {
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let row = app.buttons["more.settings"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let entry = app.buttons["settings.import"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        XCTAssertTrue(app.navigationBars["Import data"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTabBarIsHiddenDuringImport() {
        let app = launch()
        openImport(app)
        XCTAssertFalse(app.tabBars.firstMatch.exists)

        let source = app.buttons["import.source.moneyLover"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        source.tap()
        XCTAssertTrue(app.buttons["import.commit"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        var swipes = 0
        while !element.isHittable && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
    }

    @MainActor
    func testImportFromSettings() {
        let app = launch()
        openImport(app)

        let source = app.buttons["import.source.moneyLover"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        source.tap()

        let commit = app.buttons["import.commit"]
        XCTAssertTrue(commit.waitForExistence(timeout: 10))
        XCTAssertTrue(commit.label.contains("120"))

        let duplicates = app.buttons["import.section.duplicates"]
        XCTAssertTrue(duplicates.waitForExistence(timeout: 5))
        reveal(duplicates, in: app)
        duplicates.tap()
        let addAll = app.buttons["import.bulk.addAll"]
        XCTAssertTrue(addAll.waitForExistence(timeout: 5))
        addAll.tap()
        app.navigationBars["Duplicates"].buttons.element(boundBy: 0).tap()

        XCTAssertTrue(commit.waitForExistence(timeout: 5))
        let updated = NSPredicate(format: "label CONTAINS '122'")
        expectation(for: updated, evaluatedWith: commit)
        waitForExpectations(timeout: 5)
        commit.tap()

        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'transactions added'")).firstMatch
                .waitForExistence(timeout: 10))
        let done = app.buttons["import.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Import data"].exists)
    }

    @MainActor
    func testImportDisabledOffline() {
        let app = launch(offline: true)
        openImport(app)

        let source = app.buttons["import.source.moneyLover"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertFalse(source.isEnabled)
        XCTAssertTrue(app.staticTexts["Connect to the internet to import"].exists)
    }
}
