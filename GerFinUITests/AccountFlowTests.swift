import XCTest

final class AccountFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAddAndArchiveAccount() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))

        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let accounts = app.buttons["more.accounts"]
        XCTAssertTrue(accounts.waitForExistence(timeout: 5))
        accounts.tap()

        XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Main"].waitForExistence(timeout: 5))

        let add = app.buttons["accounts.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        let name = app.textFields["account.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Travel")

        let startingBalance = app.buttons["account.startingBalance"]
        XCTAssertTrue(startingBalance.waitForExistence(timeout: 5))
        startingBalance.tap()
        for key in ["numberPad.5", "numberPad.0", "numberPad.0", "numberPad.thousand"] {
            app.buttons[key].tap()
        }

        let save = app.buttons["account.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let row = app.staticTexts["Travel"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let archive = app.buttons["account.archive"]
        XCTAssertTrue(archive.waitForExistence(timeout: 5))
        archive.tap()

        let confirm = app.buttons["Archive"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        let archivedSection = app.buttons["accounts.archivedSection"].firstMatch
        XCTAssertTrue(archivedSection.waitForExistence(timeout: 5))
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.staticTexts["Travel"])
        waitForExpectations(timeout: 5)
        archivedSection.tap()

        XCTAssertTrue(app.staticTexts["Travel"].waitForExistence(timeout: 5))
    }
}
