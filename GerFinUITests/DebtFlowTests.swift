import XCTest

final class DebtFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func row(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'debts.row.' AND label CONTAINS %@", text))
            .firstMatch
    }

    @MainActor
    func testHistoryDeleteAsksForConfirmation() {
        let app = launch()
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let entry = app.buttons["more.debts"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()

        app.buttons["debts.add"].tap()
        XCTAssertTrue(app.buttons["debts.form.amount"].waitForExistence(timeout: 5))
        for key in ["numberPad.5", "numberPad.0", "numberPad.thousand"] {
            app.buttons[key].tap()
        }
        let person = app.textFields["debts.form.person"]
        person.tap()
        person.typeText("Mai")
        let save = app.buttons["debts.form.save"]
        save.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: save)
        waitForExpectations(timeout: 5)

        let mai = row(app, containing: "Mai")
        XCTAssertTrue(mai.waitForExistence(timeout: 5))
        mai.swipeLeft()
        let history = app.buttons["History"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()

        let entries = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'debts.history.row.'"))
        let historyRow = entries.firstMatch
        XCTAssertTrue(historyRow.waitForExistence(timeout: 5))
        historyRow.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()

        let confirm = app.buttons["debts.history.deleteConfirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(historyRow.exists)
        confirm.tap()

        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: historyRow)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testCreateLoanAndRecordPartialRepayment() {
        let app = launch()
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let entry = app.buttons["more.debts"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        XCTAssertTrue(app.navigationBars["Debts & loans"].waitForExistence(timeout: 5))

        app.buttons["debts.add"].tap()
        XCTAssertTrue(app.buttons["debts.form.amount"].waitForExistence(timeout: 5))
        for key in ["numberPad.1", "numberPad.0", "numberPad.0", "numberPad.thousand"] {
            app.buttons[key].tap()
        }
        let person = app.textFields["debts.form.person"]
        person.tap()
        person.typeText("Lan")
        let save = app.buttons["debts.form.save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: save)
        waitForExpectations(timeout: 5)

        let lan = row(app, containing: "Lan")
        XCTAssertTrue(lan.waitForExistence(timeout: 5))
        XCTAssertTrue(lan.label.contains("100,000"))
        XCTAssertTrue(app.staticTexts["They owe you"].exists)

        lan.staticTexts["Lan"].tap()
        let repayment = app.buttons["debts.repayment.amount"]
        XCTAssertTrue(repayment.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["numberPad.delete"].exists)
        repayment.tap()
        for _ in 0..<10 { app.buttons["numberPad.delete"].tap() }
        for key in ["numberPad.4", "numberPad.0", "numberPad.thousand"] {
            app.buttons[key].tap()
        }
        let saveRepayment = app.buttons["debts.repayment.save"]
        XCTAssertTrue(saveRepayment.isEnabled)
        saveRepayment.tap()

        let updated = NSPredicate(format: "label CONTAINS '60,000'")
        expectation(for: updated, evaluatedWith: row(app, containing: "Lan"))
        waitForExpectations(timeout: 5)
    }
}
