import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testAppLaunchesAndShowsTitle() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI"]
        app.launch()
        XCTAssertTrue(app.staticTexts["GerFin"].waitForExistence(timeout: 10))
    }
}
