import XCTest

final class BudgetFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testCreateEditDeleteBudget() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        let menu = app.buttons["dashboard.accountMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        let budgets = app.buttons["dashboard.budgets"]
        XCTAssertTrue(budgets.waitForExistence(timeout: 5))
        budgets.tap()

        XCTAssertTrue(app.navigationBars["Budgets"].waitForExistence(timeout: 5))
        let add = app.buttons["budgets.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        let target = app.buttons["budgets.form.target"]
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        target.tap()
        let food = app.buttons["Food & Dining"].firstMatch
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        food.tap()

        let amount = app.textFields["budgets.form.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("1000000")

        let save = app.buttons["budgets.form.save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'budgets.row.' AND label CONTAINS 'Food & Dining'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("1,000,000"))
        rows.firstMatch.tap()

        let editAmount = app.textFields["budgets.form.amount"]
        XCTAssertTrue(editAmount.waitForExistence(timeout: 5))
        editAmount.tap()
        let clear = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12)
        editAmount.typeText(clear)
        editAmount.typeText("2000000")
        let saveEdit = app.buttons["budgets.form.save"]
        XCTAssertTrue(saveEdit.isEnabled)
        saveEdit.tap()

        let edited = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'budgets.row.' AND label CONTAINS 'Food & Dining' AND label CONTAINS '2,000,000'"))
        XCTAssertTrue(edited.firstMatch.waitForExistence(timeout: 5))
        edited.firstMatch.tap()

        let delete = app.buttons["budgets.form.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let confirm = app.buttons["budgets.form.deleteConfirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        XCTAssertTrue(app.navigationBars["Budgets"].waitForExistence(timeout: 5))
        let gone = NSPredicate(format: "count == 0")
        expectation(for: gone, evaluatedWith: rows)
        waitForExpectations(timeout: 5)
    }
}
