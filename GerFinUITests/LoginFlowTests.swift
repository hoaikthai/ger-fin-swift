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
        let accountMenu = app.buttons["dashboard.accountMenu"]
        XCTAssertTrue(accountMenu.waitForExistence(timeout: 5))
        openAccountMenu(accountMenu)
        app.buttons["Logout"].tap()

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

    /// The first tap can be swallowed while the dashboard is still settling after the
    /// "Save Password?" prompt, so retry until the menu item appears.
    private func openAccountMenu(_ accountMenu: XCUIElement) {
        for _ in 0..<3 {
            accountMenu.tap()
            if app.buttons["Logout"].waitForExistence(timeout: 3) { return }
        }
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
