import XCTest

final class SwipeTests: XCTestCase {
    @MainActor func testRetryKeepsCardAndButtonsSaveBothDecisions() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-failure"]
        app.launch()
        let like = app.buttons["swipe.like"]
        XCTAssertTrue(like.waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let original = card.value as? String
        like.tap()
        XCTAssertTrue(app.staticTexts["swipe.error"].waitForExistence(timeout: 5))
        XCTAssertEqual(card.value as? String, original)
        XCTAssertFalse(like.isEnabled)
        app.buttons["Try again"].tap()
        let changed = NSPredicate { _, _ in card.value as? String != original }
        expectation(for: changed, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        app.buttons["swipe.pass"].tap()
        XCTAssertTrue(app.buttons["tab.feed"].exists)
        app.buttons["tab.feed"].tap()
        XCTAssertFalse(app.buttons["swipe.like"].exists)
        let tabs = ["feed", "messages", "swipe", "discover", "profile"].map { app.buttons["tab." + $0].frame.midX }
        XCTAssertEqual(tabs, tabs.sorted())
        app.buttons["tab.swipe"].tap()
        XCTAssertTrue(like.waitForExistence(timeout: 5))
    }

    @MainActor func testPhotoTapsAndVerticalBrowsingAndPartialDragDoNotSubmit() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let original = card.value as? String
        let gallery = app.descendants(matching: .any).matching(identifier: "swipe.photos").firstMatch
        let firstPhoto = gallery.value as? String
        XCTAssertNotNil(firstPhoto)
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.25)).tap()
        XCTAssertNotEqual(gallery.value as? String, firstPhoto)
        XCTAssertEqual(card.value as? String, original)
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.25)).tap()
        XCTAssertEqual(gallery.value as? String, firstPhoto)
        XCTAssertEqual(card.value as? String, original)
        card.swipeUp()
        XCTAssertEqual(card.value as? String, original)
        let start = app.staticTexts["A new player to discover"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 15, dy: 0)))
        XCTAssertEqual(card.value as? String, original)
        XCTAssertTrue(app.buttons["swipe.like"].isEnabled)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Swipe body after browsing and cancelled drag"
        screenshot.lifetime = .keepAlways; add(screenshot)
    }
    @MainActor func testCommittedBodySwipesBothWaysWithReduceMotion() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-reduce-motion"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        for direction: CGFloat in [1, -1] {
            let original = card.value as? String
            XCTAssertNotNil(original)
            card.swipeUp()
            let title = app.staticTexts["A new player to discover"]
            XCTAssertTrue(title.isHittable)
            let start = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: direction * 170, dy: 0)))
            expectation(for: NSPredicate { _, _ in card.value as? String != original }, evaluatedWith: nil)
            waitForExpectations(timeout: 5)
        }
    }

    @MainActor func testPhotoAreaSwipesDecideCardsBothWays() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let partial = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        let first = card.value as? String
        partial.press(forDuration: 0.1, thenDragTo: partial.withOffset(CGVector(dx: 15, dy: 0)))
        XCTAssertEqual(card.value as? String, first)
        for direction: CGFloat in [-1, 1] {
            let original = card.value as? String
            let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: direction * 170, dy: 0)))
            expectation(for: NSPredicate { _, _ in card.value as? String != original }, evaluatedWith: nil)
            waitForExpectations(timeout: 5)
        }
    }

    @MainActor func testReceiptArrivingOnAnotherTabDoesNotTrapSavedCard() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-slow"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let original = card.value as? String
        app.buttons["swipe.like"].tap()
        app.buttons["tab.feed"].tap()
        // Leave the host absent until its provider receipt has arrived.
        let ready = expectation(description: "Delayed receipt")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { ready.fulfill() }
        waitForExpectations(timeout: 5)
        app.buttons["tab.swipe"].tap()
        expectation(for: NSPredicate { _, _ in card.value as? String != original && app.buttons["swipe.like"].isEnabled }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
    }

    @MainActor func testFractionalMatchVibePreviewUsesSuppliedLabels() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-traits"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        card.swipeUp()
        for label in ["Friendliness", "Competitiveness", "Playfulness", "Development example · not real reviews"] {
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", label)).firstMatch.exists)
        }
        XCTAssertTrue(app.buttons["swipe.like"].isHittable)
        XCTAssertTrue(app.buttons["tab.profile"].isHittable)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Fractional match vibe from code-derived example"
        screenshot.lifetime = .keepAlways; add(screenshot)
    }

}
