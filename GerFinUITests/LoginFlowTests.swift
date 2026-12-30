import XCTest

final class LoginFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI"]
        app.launch()
    }

    @MainActor
    func testLoginShowsDashboardAndLogout() {
        let email = app.textFields["login.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap()
        email.typeText("demo@gerfin.app")

        let password = app.secureTextFields["login.password"]
        password.tap()
        password.typeText("secret123")

        app.buttons["login.submit"].tap()
        dismissSavePasswordPromptIfShown()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["₫25,430,000"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Grocery Shopping"].exists)

        dismissSavePasswordPromptIfShown()
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let logout = app.buttons["more.logout"]
        XCTAssertTrue(logout.waitForExistence(timeout: 5))
        logout.tap()

        XCTAssertTrue(app.textFields["login.email"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testInvalidEmailShowsFieldError() {
        let email = app.textFields["login.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap()
        email.typeText("not-an-email")

        app.buttons["login.submit"].tap()

        XCTAssertTrue(app.staticTexts["Please enter a valid email"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Please enter your password"].exists)
    }

    private func dismissSavePasswordPromptIfShown() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for candidate in [app.buttons["Not Now"], springboard.buttons["Not Now"]] {
            if candidate.waitForExistence(timeout: 2) {
                candidate.tap()
                return
            }
        }
    }
}
