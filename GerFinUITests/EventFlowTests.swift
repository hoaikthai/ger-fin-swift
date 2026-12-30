import XCTest

final class EventFlowTests: XCTestCase {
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
    private func openEvents(_ app: XCUIApplication) {
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let row = app.buttons["more.events"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.navigationBars["Events"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCreateEventAndLinkTransaction() {
        let app = launch()
        openEvents(app)

        app.buttons["events.add"].tap()
        let name = app.textFields["event.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let icon = app.buttons["event.icon"]
        XCTAssertTrue(icon.exists)
        XCTAssertTrue(icon.label.contains("\u{1F5D3}\u{FE0F}"))
        name.tap()
        name.typeText("Ha Giang")
        let save = app.buttons["event.save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let row = app.buttons.matching(identifier: "events.row").matching(
            NSPredicate(format: "label CONTAINS 'Ha Giang'")
        ).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        app.navigationBars["Events"].buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Dashboard"].tap()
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
        description.typeText("Homestay coffee")

        let picker = app.buttons["transaction.event"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        app.swipeUp()
        var swipes = 0
        while !picker.isHittable && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        let option = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Ha Giang'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()

        let saveTransaction = app.buttons["transaction.save"]
        XCTAssertTrue(saveTransaction.waitForExistence(timeout: 5))
        saveTransaction.tap()

        openEvents(app)
        let linked = app.buttons.matching(identifier: "events.row").matching(
            NSPredicate(format: "label CONTAINS 'Ha Giang'")
        ).firstMatch
        XCTAssertTrue(linked.waitForExistence(timeout: 5))
        linked.tap()

        XCTAssertTrue(app.staticTexts["Homestay coffee"].waitForExistence(timeout: 5))
        let spent = app.staticTexts["event.spent"]
        XCTAssertTrue(spent.waitForExistence(timeout: 5))
        XCTAssertTrue(spent.label.contains("45"))
    }

    @MainActor
    func testArchivedEventInArchivedSection() {
        let app = launch()
        openEvents(app)

        XCTAssertTrue(app.staticTexts["Active"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Archived"].exists)
        let archived = app.buttons.matching(identifier: "events.row").matching(
            NSPredicate(format: "label CONTAINS 'Summer holiday'")
        ).firstMatch
        XCTAssertTrue(archived.waitForExistence(timeout: 5))
        let active = app.buttons.matching(identifier: "events.row").matching(
            NSPredicate(format: "label CONTAINS 'Autumn trip'")
        ).firstMatch
        XCTAssertTrue(active.exists)
        XCTAssertLessThan(active.frame.minY, app.staticTexts["Archived"].frame.minY)
        XCTAssertGreaterThan(archived.frame.minY, app.staticTexts["Archived"].frame.minY)
    }
}
