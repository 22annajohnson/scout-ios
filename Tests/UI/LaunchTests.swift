import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testSmokeLaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["--contract-fixture"]
        app.launch()

        XCTAssertTrue(app.staticTexts["SCOUT"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields["field.Email address"].exists)
        XCTAssertTrue(app.secureTextFields["field.Password"].exists)
        app.buttons["Show password"].tap()
        XCTAssertTrue(app.textFields["field.Password"].exists)
        app.buttons["Hide password"].tap()
        XCTAssertTrue(app.secureTextFields["field.Password"].exists)
        XCTAssertEqual(app.state, .runningForeground)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Native contract login"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
