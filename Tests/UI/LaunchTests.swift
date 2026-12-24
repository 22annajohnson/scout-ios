import XCTest

final class LaunchTests: XCTestCase {
    @MainActor func testCreateAccountFocusAfterSignOut() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--signout-signup-fixture"]
        app.launch()
        let signOut = app.buttons["Sign out"]
        XCTAssertTrue(signOut.waitForExistence(timeout: 10))
        signOut.tap()
        let create = app.buttons["New here? Create an account"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        let email = app.textFields["field.Email address"]
        XCTAssertTrue(app.secureTextFields["field.Confirm password"].waitForExistence(timeout: 5))
        email.tap()
        email.typeText("test@example.com")
        XCTAssertEqual(email.value as? String, "test@example.com")
        let password = app.secureTextFields["field.Password"]
        for _ in 0..<3 where !password.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        password.tap()
        password.typeText("sample-only")
        XCTAssertEqual(email.value as? String, "test@example.com")
    }

    @MainActor func testLoginKeepsTypedTextAcrossFocusChanges() {
        let app = XCUIApplication()
        app.launchArguments = ["--contract-fixture"]
        app.launch()
        let email = app.textFields["field.Email address"]
        let password = app.secureTextFields["field.Password"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap()
        email.typeText("scout.test+typing@example.com")
        XCTAssertEqual(email.value as? String, "scout.test+typing@example.com")
        password.tap()
        password.typeText("test-only-123")
        app.buttons["Show password"].tap()
        let visible = app.textFields["field.Password"]
        XCTAssertEqual(visible.value as? String, "test-only-123")
        visible.typeText("4")
        app.buttons["Hide password"].tap()
        password.typeText("5")
        email.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        email.typeText("x")
        XCTAssertEqual(email.value as? String, "scout.test+typing@example.comx")
        app.buttons["Show password"].tap()
        XCTAssertEqual(app.textFields["field.Password"].value as? String, "test-only-12345")
    }

    @MainActor func testBackendPresentationHeaderAndFormRender() {
        let app = XCUIApplication()
        app.launchArguments = ["--onboarding-fixture"]
        app.launchEnvironment["SCOUT_ONBOARDING_FIXTURE"] = "onboarding-v2-basics"
        app.launch()
        XCTAssertTrue(app.textFields["field.First name"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["brand.scout"].exists)
        let back = app.buttons["Back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(back.frame.width, 44)
        XCTAssertGreaterThanOrEqual(back.frame.height, 44)
        back.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap()
        // The offline provider rejects submissions, including Back.
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testSlowOnboardingKeepsScreenVisibleAndUsesBrandedLoading() {
        let app = XCUIApplication()
        app.launchArguments = ["--onboarding-fixture", "--slow-onboarding-fixture"]
        app.launch()
        XCTAssertTrue(app.otherElements["scout.loading"].waitForExistence(timeout: 5))
        let name = app.textFields["field.First name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap(); name.typeText("Alex"); app.buttons["keyboard.dismiss.First name"].tap()
        let age = app.textFields["field.Age"]
        for _ in 0..<4 where !age.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        age.tap(); age.typeText("25"); app.buttons["keyboard.dismiss.Age"].tap()
        let next = app.buttons["Next up"]
        for _ in 0..<4 where !next.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        next.tap()
        XCTAssertTrue(app.otherElements["onboarding.activity"].waitForExistence(timeout: 1))
        XCTAssertTrue(name.exists, "Saving keeps the current composition mounted")
        XCTAssertFalse(app.otherElements["scout.loading"].exists, "Intermediate saves must not replace the screen")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testOnboardingBasicsRetainsEditingAndKeepsActionsReachable() {
        let app = XCUIApplication()
        app.launchArguments = ["--onboarding-fixture"]
        app.launch()
        let name = app.textFields["field.First name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap(); name.typeText("Alex")
        XCTAssertEqual(name.value as? String, "Alex")
        app.buttons["keyboard.dismiss.First name"].tap()
        let age = app.textFields["field.Age"]
        for _ in 0..<4 where !age.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        age.tap(); age.typeText("25")
        XCTAssertEqual(age.value as? String, "25")
        app.buttons["keyboard.dismiss.Age"].tap()
        let next = app.buttons["Next up"]
        for _ in 0..<4 where !next.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        XCTAssertTrue(next.isHittable)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Onboarding basics after keyboard editing"
        screenshot.lifetime = .keepAlways; add(screenshot)
    }

    @MainActor func testRecoveryFormFitsAndUsesNativeValidation() {
        let app = XCUIApplication()
        app.launchArguments = ["--recovery-fixture"]
        app.launch()
        let password = app.secureTextFields["field.New password"]
        XCTAssertTrue(password.waitForExistence(timeout: 10))
        password.tap(); password.typeText("test-only-password")
        password.typeText("\n")
        let save = app.buttons["Save new password"]
        for _ in 0..<4 where !save.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        XCTAssertTrue(save.isHittable)
        save.tap()
        XCTAssertTrue(app.alerts.staticTexts["Your passwords don’t match."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["session.verifiedUserID"].exists)
        app.alerts.buttons["OK"].tap()
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Recovery form after keyboard dismissal"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor func testDevelopmentMockPoliciesEnableSignupWithVisibleNotice() {
        let app = XCUIApplication()
        app.launchArguments = ["--signup-mock-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["Create account"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Create account"].isEnabled)
        let notice = app.staticTexts["Development testing uses mock Terms and Privacy policies."]
        for _ in 0..<3 where !notice.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        XCTAssertTrue(notice.isHittable)
    }

    @MainActor func testSignupValidationDisplaysServerMessage() {
        let app = XCUIApplication()
        app.launchArguments = ["--signup-mock-fixture"]
        app.launch()
        XCTAssertTrue(app.textFields["field.Email address"].waitForExistence(timeout: 10))
        let create = app.buttons["Create account"]
        for _ in 0..<4 where !create.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        create.tap()
        XCTAssertTrue(app.alerts.staticTexts["Enter your email address and password."].waitForExistence(timeout: 5))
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
        let initialPosition = create.frame.minY
        app.scrollViews["screen.scroll"].swipeUp()
        XCTAssertEqual(create.frame.minY, initialPosition, accuracy: 1, "Fitting content should stay fixed.")
        create.tap()
        XCTAssertTrue(app.secureTextFields["field.Confirm password"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Create account"].isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["legal.terms"].exists)
        let back = app.buttons["Back to sign in"]
        for _ in 0..<4 where !back.isHittable { app.scrollViews["screen.scroll"].swipeUp() }
        back.tap()
        XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 10))
        app.buttons["Forgot password?"].tap()
        let send = app.buttons["Send reset link"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        send.tap()
        XCTAssertTrue(app.alerts.staticTexts["Enter your email address."].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        app.buttons["Back to sign in"].tap()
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
        XCTAssertFalse(app.buttons["keyboard.dismiss.Email address"].exists)
        email.typeText("\n")
        let confirmation = app.secureTextFields["field.Confirm password"]
        for _ in 0..<3 where !confirmation.isHittable {
            app.scrollViews["screen.scroll"].swipeUp()
        }
        XCTAssertTrue(confirmation.isHittable)
        confirmation.tap(); confirmation.typeText("test-only-password")
        XCTAssertFalse(app.buttons["keyboard.dismiss.Confirm password"].exists)
        confirmation.typeText("\n")
        let back = app.buttons["Back to sign in"]
        for _ in 0..<4 where !back.isHittable {
            app.scrollViews["screen.scroll"].swipeUp()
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
    func testSignInUsesSystemKeyboardWithoutDuplicateDone() {
        let app = XCUIApplication()
        app.launchArguments = ["--contract-fixture"]
        app.launch()
        let password = app.secureTextFields["field.Password"]
        XCTAssertTrue(password.waitForExistence(timeout: 10))
        password.tap()
        password.typeText("test-only")
        XCTAssertFalse(app.buttons["keyboard.dismiss.Password"].exists)
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(password.frame.maxY + 12, keyboard.frame.minY)
            XCTAssertLessThanOrEqual(app.buttons["Show password"].frame.maxY, keyboard.frame.minY)
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Sign in with password focused"
        shot.lifetime = .keepAlways
        add(shot)
        password.typeText("\n")
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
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
