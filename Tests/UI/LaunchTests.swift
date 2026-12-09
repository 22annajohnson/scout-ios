import XCTest

final class LaunchTests: XCTestCase {
    @MainActor func testDevelopmentMockPoliciesEnableSignupWithVisibleNotice() {
        let app = XCUIApplication()
        app.launchArguments = ["--signup-mock-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["Create account"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Create account"].isEnabled)
        let notice = app.staticTexts["Development testing uses mock Terms and Privacy policies."]
        for _ in 0..<3 where !notice.isHittable { app.scrollViews["screen.overflow"].swipeUp() }
        XCTAssertTrue(notice.isHittable)
    }

    @MainActor func testSignupValidationDisplaysServerMessage() {
        let app = XCUIApplication()
        app.launchArguments = ["--signup-mock-fixture"]
        app.launch()
        let email = app.textFields["field.Email address"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap(); email.typeText("player@example.com")
        app.buttons["keyboard.dismiss.Email address"].tap()
        let password = app.secureTextFields["field.Password"]
        for _ in 0..<3 where !password.isHittable { app.scrollViews["screen.overflow"].swipeUp() }
        password.tap(); password.typeText("test-password")
        app.buttons["keyboard.dismiss.Password"].tap()
        let confirmation = app.secureTextFields["field.Confirm password"]
        for _ in 0..<3 where !confirmation.isHittable { app.scrollViews["screen.overflow"].swipeUp() }
        confirmation.tap(); confirmation.typeText("different-confirmation")
        app.buttons["keyboard.dismiss.Confirm password"].tap()
        let create = app.buttons["Create account"]
        for _ in 0..<4 where !create.isHittable { app.scrollViews["screen.overflow"].swipeUp() }
        create.tap()
        XCTAssertTrue(app.alerts.staticTexts["Your passwords don’t match."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["session.verifiedUserID"].exists)
    }

    @MainActor func testOptInLiveSignupNavigationUsesDevelopmentGate() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-live-screen-check") else {
            throw XCTSkip("Isolated local BFF navigation check not requested.")
        }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8081"
        app.launch()
        let create = app.buttons["New here? Create an account"]
        XCTAssertTrue(create.waitForExistence(timeout: 20))
        XCTAssertFalse(app.scrollViews["screen.overflow"].exists, "The normal login should remain fixed when it fits.")
        create.tap()
        XCTAssertTrue(app.secureTextFields["field.Confirm password"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Create account"].isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["legal.terms"].exists)
        let back = app.buttons["Back to sign in"]
        for _ in 0..<4 where !back.isHittable { app.scrollViews["screen.overflow"].swipeUp() }
        back.tap()
        XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 10))
    }

    @MainActor func testSignupShowsLegalLinksButUnapprovedPoliciesBlockSubmission() {
        let app = XCUIApplication()
        app.launchArguments = ["--signup-fixture"]
        app.launch()
        XCTAssertTrue(app.secureTextFields["field.Confirm password"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Create account"].isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["legal.privacy"].exists)
        let email = app.textFields["field.Email address"]
        email.tap(); email.typeText("player@example.com")
        XCTAssertTrue(email.isHittable)
        app.buttons["keyboard.dismiss.Email address"].tap()
        let confirmation = app.secureTextFields["field.Confirm password"]
        for _ in 0..<3 where !confirmation.isHittable {
            app.scrollViews["screen.overflow"].swipeUp()
        }
        XCTAssertTrue(confirmation.isHittable)
        confirmation.tap(); confirmation.typeText("test-only-password")
        app.buttons["keyboard.dismiss.Confirm password"].tap()
        let back = app.buttons["Back to sign in"]
        for _ in 0..<4 where !back.isHittable {
            app.scrollViews["screen.overflow"].swipeUp()
        }
        XCTAssertTrue(back.isHittable)
        XCTAssertGreaterThan(app.buttons["Create account"].frame.minY,
                             app.descendants(matching: .any)["legal.privacy"].frame.maxY,
                             "Actions follow the complete form and legal content instead of covering them.")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Signup keyboard and unapproved legal gate"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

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
