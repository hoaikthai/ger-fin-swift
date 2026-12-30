import XCTest

final class CategoryFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAddAndHideCategory() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))

        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let categories = app.buttons["more.categories"]
        XCTAssertTrue(categories.waitForExistence(timeout: 5))
        categories.tap()

        XCTAssertTrue(app.navigationBars["Categories"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Food & Dining"].waitForExistence(timeout: 5))

        let add = app.buttons["categories.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        let name = app.textFields["category.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Pets")

        let icon = app.buttons["category.icon"]
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
        icon.tap()
        let pizza = app.buttons["emoji.cell.\u{1F355}"]
        XCTAssertTrue(pizza.waitForExistence(timeout: 5))
        pizza.tap()
        XCTAssertTrue(pizza.waitForNonExistence(timeout: 5))

        let save = app.buttons["category.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let row = app.staticTexts["Pets"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        app.navigationBars["Categories"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Dashboard"].tap()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 5))
        let addVisible = app.buttons["dashboard.add"]
        XCTAssertTrue(addVisible.waitForExistence(timeout: 5))
        addVisible.tap()
        XCTAssertTrue(app.buttons["transaction.category.cat-food"].waitForExistence(timeout: 5))
        let moreTile = app.buttons["transaction.category.more"]
        XCTAssertTrue(moreTile.waitForExistence(timeout: 5))
        moreTile.tap()
        let visiblePets = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Pets'")).firstMatch
        XCTAssertTrue(visiblePets.waitForExistence(timeout: 5))
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        let cancelForm = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancelForm.waitForExistence(timeout: 5))
        cancelForm.tap()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 5))

        more.tap()
        XCTAssertTrue(categories.waitForExistence(timeout: 5))
        categories.tap()
        XCTAssertTrue(app.navigationBars["Categories"].waitForExistence(timeout: 5))
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let active = app.switches["category.active"]
        XCTAssertTrue(active.waitForExistence(timeout: 5))
        active.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(active.value as? String, "0")

        let saveHidden = app.buttons["category.save"]
        XCTAssertTrue(saveHidden.isEnabled)
        saveHidden.tap()

        let hiddenHeader = app.staticTexts["Hidden"].firstMatch
        XCTAssertTrue(hiddenHeader.waitForExistence(timeout: 5))
        let pets = app.staticTexts["Pets"]
        XCTAssertTrue(pets.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(pets.frame.minY, hiddenHeader.frame.minY)

        app.navigationBars["Categories"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Dashboard"].tap()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 5))

        let addTransaction = app.buttons["dashboard.add"]
        XCTAssertTrue(addTransaction.waitForExistence(timeout: 5))
        addTransaction.tap()

        let food = app.buttons["transaction.category.cat-food"]
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        let hiddenMoreTile = app.buttons["transaction.category.more"]
        XCTAssertTrue(hiddenMoreTile.waitForExistence(timeout: 5))
        hiddenMoreTile.tap()
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'transaction.categoryPicker.'")).firstMatch.waitForExistence(
                timeout: 5))
        let petsOption = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Pets'"))
        XCTAssertEqual(petsOption.count, 0)
    }
}
