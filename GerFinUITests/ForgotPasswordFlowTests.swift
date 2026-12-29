import XCTest

final class ForgotPasswordFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI"]
        app.launch()
    }

    @MainActor
    func testResetPasswordReturnsToLoginWithEmail() {
        let loginEmail = app.textFields["login.email"]
        XCTAssertTrue(loginEmail.waitForExistence(timeout: 10))
        loginEmail.tap()
        loginEmail.typeText("demo@gerfin.app")

        app.buttons["login.forgotPassword"].tap()

        let email = app.textFields["forgot.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        XCTAssertEqual(email.value as? String, "demo@gerfin.app")
        app.buttons["forgot.sendCode"].tap()

        let code = app.textFields["forgot.code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        code.tap()
        code.typeText("123456")

        let password = String(UUID().uuidString.prefix(12))
        let newPassword = app.secureTextFields["forgot.newPassword"]
        newPassword.tap()
        newPassword.typeText(password)

        let confirmPassword = app.secureTextFields["forgot.confirmPassword"]
        confirmPassword.tap()
        confirmPassword.typeText(password)

        app.buttons["forgot.submit"].tap()

        let done = app.buttons["forgot.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()

        XCTAssertTrue(loginEmail.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["forgot.done"].exists)
        XCTAssertEqual(loginEmail.value as? String, "demo@gerfin.app")
    }
}
