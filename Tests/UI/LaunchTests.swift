import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testSuppliedPresentationAndProgressRender() {
        let app = XCUIApplication()
        app.launchArguments = ["--presentation-fixture"]
        app.launch()
        XCTAssertTrue(app.images["brand.scout"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.otherElements["Your setup, step two of four"].exists)
        XCTAssertTrue(app.textFields["field.Email address"].exists)
        XCTAssertTrue(app.buttons["Sign in"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "BFF alternate colors padding and progress"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
    @MainActor
    func testAlternateCompositionRendersServerOrderAndNestedNotice() {
        let app = XCUIApplication()
        app.launchArguments = ["--composition-fixture"]
        app.launch()
        XCTAssertTrue(app.images["brand.scout"].waitForExistence(timeout: 10))
        let email = app.textFields["field.Email address"]
        let password = app.secureTextFields["field.Password"]
        XCTAssertTrue(email.exists); XCTAssertTrue(password.exists)
        XCTAssertLessThan(password.frame.minY, email.frame.minY)
        XCTAssertTrue(app.staticTexts["Sign in securely on your device."].exists)
        XCTAssertTrue(app.buttons["Sign in"].exists)
        XCTAssertFalse(app.buttons["Forgot password?"].exists)
    }
    @MainActor
    func testSmokeLaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["--contract-fixture"]
        app.launch()

        XCTAssertTrue(app.images["brand.scout"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.images["brand.scout"].label, "Scout")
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
