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
        let budgets = app.tabBars.buttons["Budgets"]
        XCTAssertTrue(budgets.waitForExistence(timeout: 10))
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

        let amount = app.buttons["budgets.form.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        for key in ["numberPad.1", "numberPad.thousand", "numberPad.thousand"] {
            app.buttons[key].tap()
        }
        XCTAssertTrue((amount.value as? String)?.contains("1,000,000") == true, "\(amount.value ?? "")")

        let save = app.buttons["budgets.form.save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'budgets.row.' AND label CONTAINS 'Food & Dining'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("1,000,000"), rows.firstMatch.label)
        rows.firstMatch.tap()

        let detail = app.descendants(matching: .any)["budgets.detail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Food & Dining"].waitForExistence(timeout: 5))
        let spent = app.staticTexts["budgets.detail.spent"]
        XCTAssertTrue(spent.waitForExistence(timeout: 5))
        XCTAssertTrue(spent.label.contains("1,000,000"))
        XCTAssertTrue(app.descendants(matching: .any)["budgets.detail.chart"].exists)

        let edit = app.buttons["budgets.detail.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()

        let editAmount = app.buttons["budgets.form.amount"]
        XCTAssertTrue(editAmount.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["numberPad.delete"].exists)
        editAmount.tap()
        for _ in 0..<12 { app.buttons["numberPad.delete"].tap() }
        for key in ["numberPad.2", "numberPad.thousand", "numberPad.thousand"] {
            app.buttons[key].tap()
        }
        let saveEdit = app.buttons["budgets.form.save"]
        XCTAssertTrue(saveEdit.isEnabled)
        saveEdit.tap()

        let editedSpent = app.staticTexts.matching(
            NSPredicate(format: "identifier == 'budgets.detail.spent' AND label CONTAINS '2,000,000'"))
        XCTAssertTrue(editedSpent.firstMatch.waitForExistence(timeout: 5), app.staticTexts["budgets.detail.spent"].label)

        app.navigationBars.buttons["Budgets"].tap()
        let edited = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'budgets.row.' AND label CONTAINS 'Food & Dining' AND label CONTAINS '2,000,000'"))
        XCTAssertTrue(edited.firstMatch.waitForExistence(timeout: 5))
        edited.firstMatch.tap()

        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()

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
