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

        XCTAssertTrue(app.buttons["transaction.amount"].waitForExistence(timeout: 5))
        for key in ["numberPad.4", "numberPad.5", "numberPad.thousand"] {
            let button = app.buttons[key]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }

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

    @MainActor
    func testAccountSelectorSitsAboveTheAmount() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        let add = app.buttons["dashboard.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()

        let account = app.descendants(matching: .any)["transaction.account"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        let amount = app.buttons["transaction.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertLessThan(account.frame.minY, amount.frame.minY)
    }

    @MainActor
    func testExcludedTransactionShowsIcon() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Coffee Shop"].waitForExistence(timeout: 10))

        let icon = app.images["Excluded from reports"]
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
    }

    @MainActor
    func testNumberPadEntersAGroupedAmount() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))

        let add = app.buttons["dashboard.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        let amount = app.buttons["transaction.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["numberPad.thousand"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["numberPad.decimal"].exists)
        for key in ["numberPad.1", "numberPad.2", "numberPad.5", "numberPad.thousand", "numberPad.delete"] {
            app.buttons[key].tap()
        }

        let grouped = NSPredicate(format: "value CONTAINS '12,500'")
        expectation(for: grouped, evaluatedWith: amount)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testViewAllListsRowsForCurrentMonth() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))

        let add = app.buttons["dashboard.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        XCTAssertTrue(app.buttons["transaction.amount"].waitForExistence(timeout: 5))
        for key in ["numberPad.4", "numberPad.5", "numberPad.thousand"] {
            let button = app.buttons[key]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }

        let coffee = app.buttons["transaction.category.cat-coffee"]
        XCTAssertTrue(coffee.waitForExistence(timeout: 5))
        coffee.tap()

        let moreDetails = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More details'")).firstMatch
        XCTAssertTrue(moreDetails.waitForExistence(timeout: 5))
        moreDetails.tap()

        let description = app.textFields["transaction.description"]
        XCTAssertTrue(description.waitForExistence(timeout: 5))
        description.tap()
        description.typeText("List latte")

        let save = app.buttons["transaction.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.staticTexts["List latte"].waitForExistence(timeout: 5))

        let transactionsTab = app.tabBars.buttons["Transactions"]
        XCTAssertTrue(transactionsTab.waitForExistence(timeout: 5))
        transactionsTab.tap()

        let list = app.descendants(matching: .any)["transactions.list"]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        XCTAssertTrue(list.staticTexts["List latte"].waitForExistence(timeout: 5))
        let today = Date.now.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let todayHeader = list.staticTexts.matching(NSPredicate(format: "label ==[c] %@", today)).firstMatch
        XCTAssertTrue(todayHeader.waitForExistence(timeout: 5))

        let next = app.buttons["transactions.nextMonth"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertFalse(next.isEnabled)

        let previous = app.buttons["transactions.previousMonth"]
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        let grocery = app.staticTexts["Grocery Shopping"]
        var taps = 0
        while !grocery.waitForExistence(timeout: 1) && taps < 24 {
            previous.tap()
            taps += 1
        }
        XCTAssertTrue(grocery.exists)
        XCTAssertTrue(app.staticTexts["October 2026"].exists)
        XCTAssertFalse(list.staticTexts["List latte"].exists)
        XCTAssertTrue(next.isEnabled)
    }
}
