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
    func testTransferWithFeeSavesTheFeeExpense() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let accounts = app.buttons["more.accounts"]
        XCTAssertTrue(accounts.waitForExistence(timeout: 5))
        accounts.tap()
        let addAccount = app.buttons["accounts.add"]
        XCTAssertTrue(addAccount.waitForExistence(timeout: 5))
        addAccount.tap()
        let name = app.textFields["account.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Savings")
        let saveAccount = app.buttons["account.save"]
        XCTAssertTrue(saveAccount.waitForExistence(timeout: 5))
        saveAccount.tap()
        XCTAssertTrue(app.staticTexts["Savings"].waitForExistence(timeout: 5))

        let dashboard = app.tabBars.buttons["Dashboard"]
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.tap()
        let add = app.buttons["dashboard.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        let transferMode = app.segmentedControls.buttons["Transfer"]
        XCTAssertTrue(transferMode.waitForExistence(timeout: 5))
        transferMode.tap()

        let to = app.buttons["transaction.to"]
        XCTAssertTrue(to.waitForExistence(timeout: 5))
        to.tap()
        let savings = app.buttons["Savings"]
        XCTAssertTrue(savings.waitForExistence(timeout: 5))
        savings.tap()

        let amount = app.buttons["transaction.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        for key in ["numberPad.1", "numberPad.0", "numberPad.0", "numberPad.thousand"] {
            app.buttons[key].tap()
        }

        let toggle = app.switches["transaction.fee.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.switches.firstMatch.tap()
        let fee = app.buttons["transaction.fee"]
        XCTAssertTrue(fee.waitForExistence(timeout: 5))

        let save = app.buttons["transaction.save"]
        XCTAssertFalse(save.isEnabled)
        for key in ["numberPad.5", "numberPad.thousand"] {
            app.buttons[key].tap()
        }
        let feeValue = NSPredicate(format: "value CONTAINS '5,000'")
        expectation(for: feeValue, evaluatedWith: fee)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(amount.value.map { "\($0)".contains("100,000") } ?? false)

        XCTAssertTrue(save.isEnabled)
        save.tap()

        XCTAssertTrue(app.staticTexts["Transfer fee"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Transfer"].firstMatch.waitForExistence(timeout: 5))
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

    @MainActor
    func testMonthPickerJumpsToAnOlderMonth() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        let transactionsTab = app.tabBars.buttons["Transactions"]
        XCTAssertTrue(transactionsTab.waitForExistence(timeout: 5))
        transactionsTab.tap()

        let title = app.buttons["transactions.monthTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let before = title.label
        title.tap()

        let previousYear = app.buttons["transactions.monthPicker.previousYear"]
        XCTAssertTrue(previousYear.waitForExistence(timeout: 5))
        if previousYear.isEnabled {
            previousYear.tap()
        }
        let january = app.buttons["transactions.monthPicker.month.1"]
        XCTAssertTrue(january.waitForExistence(timeout: 5))
        january.tap()

        XCTAssertTrue(title.waitForExistence(timeout: 5))
        if title.label == before {
            app.buttons["transactions.previousMonth"].tap()
        }
        XCTAssertNotEqual(title.label, before)
        XCTAssertFalse(january.exists)
    }

    @MainActor
    func testDateChipsSwitchBetweenYesterdayAndToday() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        let add = app.buttons["dashboard.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()

        let yesterday = app.buttons["transaction.date.yesterday"]
        let today = app.buttons["transaction.date.today"]
        XCTAssertTrue(yesterday.waitForExistence(timeout: 5))
        yesterday.tap()
        XCTAssertTrue(yesterday.isSelected)
        XCTAssertFalse(today.isSelected)
        today.tap()
        XCTAssertTrue(today.isSelected)
        XCTAssertFalse(yesterday.isSelected)
    }
}
