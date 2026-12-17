import XCTest

final class TransactionFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAddExpenseShowsPendingRow() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Grocery Shopping"].waitForExistence(timeout: 10))

        let add = app.buttons["dashboard.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        let amount = app.textFields["transaction.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("45000")

        let coffee = app.buttons["transaction.category.cat-coffee"]
        XCTAssertTrue(coffee.waitForExistence(timeout: 5))
        coffee.tap()

        let moreDetails = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More details'")).firstMatch
        XCTAssertTrue(moreDetails.waitForExistence(timeout: 5))
        moreDetails.tap()

        let description = app.textFields["transaction.description"]
        XCTAssertTrue(description.waitForExistence(timeout: 5))
        description.tap()
        description.typeText("Test latte")

        let save = app.buttons["transaction.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let row = app.staticTexts["Test latte"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["transaction.pending"].waitForExistence(timeout: 5))

        row.tap()
        let editSave = app.buttons["transaction.save"]
        XCTAssertTrue(editSave.waitForExistence(timeout: 5))
        XCTAssertFalse(editSave.isEnabled)

        let delete = app.buttons["transaction.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let confirm = app.buttons["transaction.deleteConfirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.staticTexts["Test latte"])
        waitForExpectations(timeout: 10)
    }
}
