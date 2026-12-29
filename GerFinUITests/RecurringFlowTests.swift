import XCTest

final class RecurringFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testRepeatPauseDelete() {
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
        description.typeText("Gym")

        let repeatPicker = app.buttons["transaction.repeat"]
        XCTAssertTrue(repeatPicker.waitForExistence(timeout: 5))
        repeatPicker.tap()
        let monthly = app.buttons["Monthly"].firstMatch
        XCTAssertTrue(monthly.waitForExistence(timeout: 5))
        monthly.tap()

        let save = app.buttons["transaction.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let menu = app.buttons["dashboard.accountMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        let recurring = app.buttons["dashboard.recurring"]
        XCTAssertTrue(recurring.waitForExistence(timeout: 5))
        recurring.tap()

        XCTAssertTrue(app.navigationBars["Recurring"].waitForExistence(timeout: 5))
        let rows = app.buttons.matching(identifier: "recurring.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Active"].exists)
        XCTAssertTrue(rows.firstMatch.label.contains("Next:"))
        rows.firstMatch.tap()

        let pause = app.buttons["recurring.pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        pause.tap()

        XCTAssertTrue(app.staticTexts["Ended"].waitForExistence(timeout: 5))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(rows.firstMatch.label.contains("Paused"))
        rows.firstMatch.tap()

        let delete = app.buttons["recurring.delete"]
        var swipes = 0
        while !delete.isHittable && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let confirm = app.buttons["recurring.deleteConfirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        XCTAssertTrue(app.staticTexts["No recurring transactions yet"].waitForExistence(timeout: 5))
    }
}
