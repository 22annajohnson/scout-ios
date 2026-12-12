import XCTest

/// Explicit opt-in, local-only integration. Uses the existing native session; never handles credentials.
final class JourneyTests: XCTestCase {
    @MainActor func testOptInNormalLaunchResumesRealJourney() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-local-journey-check") else {
            throw XCTSkip("Local journey integration not requested.")
        }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8089"
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launch()
        let welcome = app.buttons["Let’s get you in"]
        if !welcome.waitForExistence(timeout: 20) {
            if app.textFields["field.Email address"].exists { throw XCTSkip("No restored development session. Sign in within the app; no credentials in the test.") }
            XCTFail("Normal launch did not reach the fresh backend onboarding state")
        }
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Normal launch — real fresh onboarding"
        screenshot.lifetime = .keepAlways; add(screenshot)
    }
}
