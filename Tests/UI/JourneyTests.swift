import XCTest

/// Explicit opt-in, local-only integration. Uses the existing native session; never handles credentials.
final class JourneyTests: XCTestCase {
    @MainActor func testBioKeyboardDismissalPreservesMultilineDraft() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--bio-editor-fixture"]
        app.launch()
        let bio = app.textFields["About you"]
        XCTAssertTrue(bio.waitForExistence(timeout: 10))
        let done = app.buttons["profile.bio.dismiss"]
        XCTAssertFalse(done.exists)
        bio.tap()
        bio.typeText("Weekend games\nDoubles")
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(bio.value as? String, "Weekend games\nDoubles")
    }

    @MainActor func testOptInRadiusConsentOnIsolatedBackend() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-radius-integration") else {
            throw XCTSkip("Requires isolated development radius data on 8090")
        }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8090"
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launch()
        continueAfterFailure = false
        let decline = app.buttons["Keep my radius"]
        XCTAssertTrue(decline.waitForExistence(timeout: 25))
        guard decline.exists else { return }
        XCTAssertTrue(app.buttons["Preferences"].exists)
        let offer = XCTAttachment(screenshot: app.screenshot())
        offer.name = "Radius offer"
        offer.lifetime = .keepAlways
        add(offer)
        decline.tap()
        XCTAssertFalse(app.scrollViews["swipe.card"].exists)
        app.buttons["swipe.reload"].tap()
        let slider = app.sliders.firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 15))
        slider.adjust(toNormalizedSliderPosition: 0.51)
        for _ in 0..<6 {
            let label = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save radius of '")).firstMatch.label
            let miles = try XCTUnwrap(Int(label.filter(\.isNumber)))
            if miles == 40 { break }
            app.buttons[miles < 40 ? "Increase radius" : "Decrease radius"].tap()
        }
        let accept = app.buttons["Save radius of 40 mi"]
        XCTAssertTrue(accept.waitForExistence(timeout: 15))
        accept.tap()
        XCTAssertTrue(app.scrollViews["swipe.card"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Preferences"].exists)
        XCTAssertFalse(app.buttons["Restore 16 mi"].exists)
        XCTAssertFalse(app.sliders["Search radius"].exists)
        app.buttons["navigation.toggle"].tap()
        app.buttons["tab.profile"].tap()
        app.buttons["Build your profile"].tap()
        let location = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Where you play")).firstMatch
        XCTAssertTrue(location.waitForExistence(timeout: 10))
        if !location.isHittable { app.swipeUp() }
        location.tap()
        XCTAssertTrue(app.staticTexts["40 mi"].waitForExistence(timeout: 5))
        app.buttons["xmark"].firstMatch.tap()
        XCTAssertTrue(location.waitForExistence(timeout: 5))
        app.buttons["xmark"].firstMatch.tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.scrollViews["swipe.card"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Preferences"].exists)
    }

    @MainActor func testOptInSearchControlsOnlyOnEmptyDeck() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-search-controls-check") else {
            throw XCTSkip("Requires empty 8090 and populated 8091 local decks")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8090"
        app.launch()
        XCTAssertTrue(app.buttons["Preferences"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.scrollViews["swipe.card"].exists)
        XCTAssertTrue(app.staticTexts["16 mi"].exists || app.staticTexts["Saved radius · 16 mi"].exists)
        app.terminate()
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8091"
        app.launch()
        XCTAssertTrue(app.scrollViews["swipe.card"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Preferences"].exists)
        XCTAssertFalse(app.staticTexts["40 mi"].exists)
        XCTAssertFalse(app.sliders["Search radius"].exists)
        app.buttons["navigation.toggle"].tap()
        app.buttons["tab.profile"].tap()
        XCTAssertTrue(app.buttons["Build your profile"].waitForExistence(timeout: 5))
    }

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
    @MainActor func testOptInLocalOnboardingReachesPersistedProfileBuilder() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-local-journey-write-check") else {
            throw XCTSkip("Local fictional journey writes not requested.")
        }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8089"
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launch()
        func tap(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 15), label)
            for _ in 0..<5 where !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: button)], timeout: 15), .completed)
            button.tap()
        }
        if app.buttons["Let’s get you in"].waitForExistence(timeout: 10) { tap("Let’s get you in") }
        let name = app.textFields["field.First name"]
        if name.waitForExistence(timeout: 5) {
            name.tap(); name.typeText("Local Journey Test"); app.buttons["keyboard.dismiss.First name"].tap()
            let age = app.textFields["field.Age"]
            for _ in 0..<5 where !age.isHittable { app.scrollViews.firstMatch.swipeUp() }
            age.tap(); age.typeText("28"); app.buttons["keyboard.dismiss.Age"].tap()
            tap("Next up")
        }
        if app.buttons["Use my location"].waitForExistence(timeout: 5) { tap("Use my location") }
        if app.buttons["That’s my game"].waitForExistence(timeout: 15) { tap("That’s my game") }
        if app.buttons["Skip for now"].waitForExistence(timeout: 10) { tap("Skip for now") }
        XCTAssertTrue(app.textFields["About you"].waitForExistence(timeout: 20), app.debugDescription)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Real onboarding completed — private profile builder"
        screenshot.lifetime = .keepAlways; add(screenshot)
        app.terminate(); app.launch()
        XCTAssertTrue(app.textFields["About you"].waitForExistence(timeout: 20), "Incomplete profile resumes after normal restart")
    }

    @MainActor func testOptInLocalPhotoPickerAndBio() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-local-journey-write-check") else { throw XCTSkip("Local fictional writes not requested") }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8089"
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launch()
        let bio = app.textFields["About you"]
        XCTAssertTrue(bio.waitForExistence(timeout: 20))
        if (bio.value as? String)?.contains("Fictional local") != true { bio.tap(); bio.typeText("Fictional local test profile. Friendly pickleball games and weekend practice.") }
        app.scrollViews.element(boundBy: app.scrollViews.count - 1).swipeDown()
        let photo = app.buttons["Add a photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 5)); photo.tap()
        let image = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 20))
        image.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Main photo"].waitForExistence(timeout: 20), app.debugDescription)
        app.buttons["Save changes"].tap()
        XCTAssertTrue(app.buttons["Save my profile"].waitForExistence(timeout: 15), app.debugDescription)
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["Save my profile"].waitForExistence(timeout: 20), "Saved overview resumes after restart")
        let picker = XCTAttachment(string: app.debugDescription)
        picker.name = "Saved profile overview controls"; picker.lifetime = .keepAlways; add(picker)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Saved profile after real photo upload and restart"; screenshot.lifetime = .keepAlways; add(screenshot)
    }

    @MainActor func testOptInLocalGameAvailabilityAndPublish() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-local-journey-write-check") else { throw XCTSkip("Local fictional writes not requested") }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8089"
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launch()
        func tap(_ label: String) {
            let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20), label)
            for _ in 0..<8 where !button.isHittable { app.scrollViews.element(boundBy: app.scrollViews.count - 1).swipeUp() }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: button)], timeout: 15), .completed)
            button.tap()
        }
        tap("Your game")
        tap("Getting comfortable"); tap("Good company"); tap("A regular partner")
        tap("Save changes")
        tap("Availability")
        tap("Time zone")
        tap("Use time zone")
        tap("Add times")
        tap("Add time")
        tap("Save times")
        tap("Save changes")
        tap("Save my profile")
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Close profile"].exists, app.debugDescription)
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Close profile"].exists, "Published profile opens directly into the app")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Published profile — real seeded deck after restart"
        screenshot.lifetime = .keepAlways; add(screenshot)
    }

    @MainActor func testOptInLocalSwipeAndMutualMatch() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-local-journey-write-check") else { throw XCTSkip("Local fictional writes not requested") }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8089"
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launch()
        let card = app.scrollViews["swipe.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        let prefix = "77000000-0000-4000-8000-"
        guard (card.value as? String)?.lowercased() == prefix + "000000000005" else { throw XCTSkip("Expected fresh seeded sequence; no decisions submitted") }
        let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        start.press(forDuration: 0.3, thenDragTo: start.withOffset(CGVector(dx: 25, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertEqual((card.value as? String)?.lowercased(), prefix + "000000000005")
        func waitFor(_ suffix: String) {
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                (card.value as? String)?.lowercased() == prefix + suffix
            }, object: nil)], timeout: 15), .completed)
        }
        card.swipeLeft()
        waitFor("000000000020")
        app.buttons["swipe.like"].tap()
        waitFor("000000000010")
        app.buttons["swipe.pass"].tap()
        waitFor("000000000001")
        card.swipeRight()
        XCTAssertTrue(app.buttons["swipe.match.close"].waitForExistence(timeout: 20), app.debugDescription)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Real new-profile mutual match"
        screenshot.lifetime = .keepAlways; add(screenshot)
        app.buttons["swipe.match.close"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertNotEqual((card.value as? String)?.lowercased(), prefix + "000000000001")
        XCTAssertFalse(app.buttons["swipe.match.close"].exists, "Acknowledged match must not replay on restore")
    }

    @MainActor func testOptInBundledEnvironmentNormalRestore() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-local-journey-check") else { throw XCTSkip("Local journey not requested") }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launch()
        XCTAssertTrue(app.scrollViews["swipe.card"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(app.buttons["Close profile"].exists)
        XCTAssertFalse(app.buttons["swipe.match.close"].exists)
    }


    @MainActor func testOptInProfileHeaderStaysFixedAndDetailReturnsToOverview() throws {
        guard FileManager.default.fileExists(atPath: "/private/tmp/scout-local-journey-navigation") else {
            throw XCTSkip("Requires a completed local profile")
        }
        let app = XCUIApplication()
        app.launchEnvironment["SCOUT_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["SCOUT_BFF_URL"] = "http://127.0.0.1:8089"
        app.launch()
        let menu = app.buttons["navigation.toggle"]
        continueAfterFailure = false
        XCTAssertTrue(menu.waitForExistence(timeout: 20), app.debugDescription)
        menu.tap()
        app.buttons["tab.profile"].tap()
        app.buttons["Build your profile"].tap()
        let game = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Your game")).firstMatch
        XCTAssertTrue(game.waitForExistence(timeout: 10))
        let logo = app.images["brand.scout"].firstMatch
        let top = logo.frame.minY
        XCTAssertGreaterThan(top, 50)
        app.swipeUp()
        XCTAssertEqual(logo.frame.minY, top, accuracy: 1)
        game.tap()
        XCTAssertTrue(app.staticTexts["How is your game?"].waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertEqual(logo.frame.minY, top, accuracy: 1)
        app.buttons["xmark"].firstMatch.tap()
        XCTAssertTrue(game.waitForExistence(timeout: 5))
    }
}
