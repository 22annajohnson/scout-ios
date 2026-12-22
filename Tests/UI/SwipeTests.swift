import XCTest

final class SwipeTests: XCTestCase {
    @MainActor func testReadOnlyCardBrowsesPhotosWithoutDecisions() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--read-only-card"]
        app.launch()
        let card = app.scrollViews["profile.cardPreview"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let gallery = app.descendants(matching: .any).matching(identifier: "swipe.photos").firstMatch
        let original = gallery.value as? String
        XCTAssertNotNil(original)
        let left = card.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.25))
        let right = card.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.25))
        right.tap()
        XCTAssertNotEqual(gallery.value as? String, original)
        left.tap()
        XCTAssertEqual(gallery.value as? String, original)
        left.press(forDuration: 0.1, thenDragTo: right)
        right.press(forDuration: 0.1, thenDragTo: left)
        XCTAssertEqual(gallery.value as? String, original)
        XCTAssertFalse(app.buttons["swipe.like"].exists)
        XCTAssertFalse(app.buttons["swipe.pass"].exists)
        // Stop before releasing so scroll momentum cannot carry the heading offscreen.
        let heading = app.staticTexts["A new player to discover"]
        let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        for _ in 0..<6 {
            if heading.exists && heading.isHittable { break }
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -180)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(heading.isHittable)
    }

    @MainActor func testBrowseSharedDaysWithoutDecidingCard() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-week"]
        app.launch()
        continueAfterFailure = false
        let card = app.scrollViews["swipe.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let candidate = card.value as? String
        let summary = app.staticTexts["swipe.sharedTimes"]
        for _ in 0..<8 {
            if summary.exists && summary.isHittable && summary.frame.midY < app.frame.midY + 50 { break }
            let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -140)))
        }
        XCTAssertEqual(summary.label, "Tue · 6:30–8 PM")
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Shared week"; capture.lifetime = .keepAlways; add(capture)
        app.buttons["swipe.day.3"].tap()
        XCTAssertEqual(summary.label, "Wed · Player 9–11 AM · No shared times")
        // Drag across the chart, independent of the changing summary text width.
        let chart = summary.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 1))
            .withOffset(CGVector(dx: 160, dy: 32))
        chart.press(forDuration: 0.1, thenDragTo: chart.withOffset(CGVector(dx: -110, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(summary.wait(for: \.label, toEqual: "Thu · 6:30–8 PM", timeout: 3))
        XCTAssertEqual(card.value as? String, candidate)
    }

    @MainActor func testSharedDaysAtAccessibilitySizeRemainSelectable() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-week", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        continueAfterFailure = false
        let card = app.scrollViews["swipe.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let candidate = card.value as? String
        let sunday = app.buttons["swipe.day.7"]
        for _ in 0..<18 {
            if sunday.exists && sunday.isHittable && sunday.frame.midY < app.frame.midY + 50 { break }
            let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -150)))
        }
        sunday.tap()
        XCTAssertEqual(app.staticTexts["swipe.sharedTimes"].label, "Sun · No shared times")
        XCTAssertEqual(card.value as? String, candidate)
    }

    @MainActor func testFindingPlayersIsCentered() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-loading-demo"]
        app.launch()
        let indicator = app.descendants(matching: .any)["swipe.searching"]
        XCTAssertTrue(indicator.waitForExistence(timeout: 5))
        XCTAssertEqual(indicator.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(indicator.frame.midY, app.frame.midY, accuracy: 48)
        XCTAssertTrue(app.scrollViews["swipe.card"].waitForExistence(timeout: 8))
        XCTAssertFalse(indicator.exists)
    }

    @MainActor func testSlowRetryKeepsEmptyStateInPlace() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-retry-demo"]
        app.launch()
        continueAfterFailure = false
        let retry = app.buttons["swipe.reload"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        let original = retry.frame
        let label = retry.label
        retry.tap()
        let progress = NSPredicate(format: "label != %@", label)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: progress, object: retry)], timeout: 1.8), .completed)
        XCTAssertEqual(retry.frame, original)
        XCTAssertTrue(app.staticTexts["swipe.empty.title"].exists)
        let done = NSPredicate(format: "label == %@", label)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: done, object: retry)], timeout: 5), .completed)
        XCTAssertEqual(retry.frame, original)
    }

    @MainActor func testProfileDetailsEmptyStatesAndVerticalBrowsingDoNotSubmit() {
        inspectProfileDetails(accessibilitySize: false)
    }

    @MainActor func testProfileDetailsAtAccessibilitySizeRemainReadableAndReachable() {
        inspectProfileDetails(accessibilitySize: true)
    }

    @MainActor private func inspectProfileDetails(accessibilitySize: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture"]
        if accessibilitySize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let candidate = card.value as? String
        let labels = ["Availability not shared", "On the court", "Format, Not shared", "Games played, Unavailable", "Attendance, Unavailable", "Player highlights", "Scout score unavailable"]
        for label in labels {
            let text = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
            for _ in 0..<18 {
                if text.exists && text.isHittable { break }
                // Small vertical moves retain each section in view and must not submit a card.
                let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -150)))
            }
            XCTAssertTrue(text.exists && text.isHittable, label)
            XCTAssertEqual(card.value as? String, candidate)
            if label == "Attendance, Unavailable" {
                let stats = XCTAttachment(screenshot: app.screenshot())
                stats.name = accessibilitySize ? "Stat tiles accessibility" : "Stat tiles standard"; stats.lifetime = .keepAlways; add(stats)
            }
        }
        XCTAssertFalse(app.staticTexts["96%"].exists)
        XCTAssertFalse(app.staticTexts["24 recent games"].exists)
        XCTAssertTrue(app.buttons["swipe.like"].isEnabled)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = accessibilitySize ? "Card details at accessibility size" : "Card details empty states"
        screenshot.lifetime = .keepAlways; add(screenshot)
    }

    @MainActor func testCardStartsWithoutHeadingAndStopsAtTop() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Find your next game"].exists)
        let card = app.scrollViews["swipe.card"]
        let gallery = app.descendants(matching: .any).matching(identifier: "swipe.photos").firstMatch
        let initialY = gallery.frame.minY
        XCTAssertEqual(initialY, card.frame.minY, accuracy: 1)
        card.swipeDown()
        XCTAssertEqual(gallery.frame.minY, initialY, accuracy: 1)
        card.swipeUp()
        XCTAssertLessThan(gallery.frame.minY, initialY)
        card.swipeDown()
        card.swipeDown()
        XCTAssertEqual(gallery.frame.minY, initialY, accuracy: 1)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Card top without heading or overscroll"; screenshot.lifetime = .keepAlways; add(screenshot)
    }

    @MainActor func testFailedBackgroundSaveKeepsRetryWhileNextCardRemainsUsable() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-failure"]
        app.launch()
        let like = app.buttons["swipe.like"]
        XCTAssertTrue(like.waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let original = card.value as? String
        like.tap()
        XCTAssertTrue(app.staticTexts["swipe.pending.error"].waitForExistence(timeout: 5))
        expectation(for: NSPredicate { _, _ in card.value as? String != original && like.isEnabled }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        app.buttons["Retry unsaved choices"].tap()
        app.buttons["swipe.pass"].tap()
        toggleNavigation(app)
        XCTAssertTrue(app.buttons["tab.feed"].exists)
        app.buttons["tab.feed"].tap()
        XCTAssertFalse(app.buttons["swipe.like"].exists)
        let tabs = ["feed", "messages", "swipe", "discover", "profile"].map { app.buttons["tab." + $0].frame.midX }
        XCTAssertEqual(tabs, tabs.sorted())
        app.buttons["tab.swipe"].tap()
        XCTAssertTrue(like.waitForExistence(timeout: 5))
    }

    @MainActor func testExistingPortableComponentsRenderAboveMessages() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--portable-inbox"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        toggleNavigation(app)
        app.buttons["tab.messages"].tap()
        let inbox = app.scrollViews["matches.inbox"]
        XCTAssertTrue(inbox.waitForExistence(timeout: 5))
        let notice = app.staticTexts["Your match updates"]
        XCTAssertTrue(notice.exists)
        let row = app.buttons["matches.row.10000000-0000-4000-8000-000000000001"]
        XCTAssertTrue(row.exists)
        XCTAssertLessThan(notice.frame.minY, row.frame.minY)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Shared notice and statistics above messages"; shot.lifetime = .keepAlways; add(shot)
        if !row.isHittable { inbox.swipeUp() }
        XCTAssertTrue(row.isHittable)
        row.tap()
        XCTAssertFalse(app.buttons["swipe.match.continue"].exists)
    }

    @MainActor func testEarlierLikerBannerOpensInboxWithoutCelebration() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--match-inbox"]
        app.launch()
        let banner = app.descendants(matching: .any).matching(identifier: "matches.banner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["swipe.match.continue"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "New match banner"; shot.lifetime = .keepAlways; add(shot)
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "View matches")).firstMatch.tap()
        XCTAssertTrue(app.scrollViews["matches.inbox"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["matches.row.10000000-0000-4000-8000-000000000001"].exists)
        XCTAssertFalse(app.buttons["swipe.match.continue"].exists)
        XCTAssertFalse(banner.exists)
        let inbox = XCTAttachment(screenshot: app.screenshot()); inbox.name = "New match inbox"; inbox.lifetime = .keepAlways; add(inbox)
    }

    @MainActor func testSlowSaveAdvancesBeforeReceiptThenShowsConfirmedMatch() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-slow", "--swipe-match"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let original = card.value as? String
        app.buttons["swipe.like"].tap()
        expectation(for: NSPredicate { _, _ in card.value as? String != original }, evaluatedWith: nil)
        waitForExpectations(timeout: 2)
        XCTAssertFalse(app.buttons["swipe.match.continue"].exists)
        XCTAssertFalse(app.staticTexts["Saving your choice…"].exists)
        XCTAssertTrue(app.buttons["swipe.match.continue"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["You’re a match."].exists)
        let transition = expectation(description: "Match dissolve completes before visual capture")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { transition.fulfill() }
        wait(for: [transition], timeout: 1)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Confirmed mutual match"; screenshot.lifetime = .keepAlways; add(screenshot)
        app.buttons["swipe.match.continue"].tap()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(card.value as? String, original)
    }

    @MainActor func testOverviewGroupsAfterFirstMessage() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--inbox-overview"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        toggleNavigation(app)
        app.buttons["tab.messages"].tap()
        XCTAssertTrue(app.buttons["inbox.new"].waitForExistence(timeout: 5))
        app.buttons["inbox.new"].tap()
        let row = app.buttons["matches.row.10000000-0000-4000-8000-000000000002"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable { app.scrollViews["matches.inbox"].swipeUp() }
        row.tap()
        let input = app.textFields["chat.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Hello")
        app.buttons["chat.send"].tap()
        XCTAssertTrue(app.staticTexts["Hello"].waitForExistence(timeout: 5))
        app.buttons["chat.back"].tap()
        XCTAssertTrue(app.staticTexts["Conversations"].waitForExistence(timeout: 5))
        app.buttons["inbox.new"].tap()
        XCTAssertFalse(row.exists)
    }

    @MainActor func testConfirmedMatchOpensMessages() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-match", "--chat-retry", "--chat-reply"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        app.buttons["swipe.like"].tap()
        let messages = app.buttons["swipe.match.messages"]
        XCTAssertTrue(messages.waitForExistence(timeout: 10))
        messages.tap()
        let input = app.textFields["chat.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["tab.messages"].exists)
        XCTAssertFalse(app.buttons["swipe.match.close"].exists)
        XCTAssertTrue(app.staticTexts["The first hello is yours."].exists)
        XCTAssertTrue(app.staticTexts["Your match"].exists)
        let empty = XCTAttachment(screenshot: app.screenshot())
        empty.name = "First conversation"; empty.lifetime = .keepAlways; add(empty)
        let text = "Want to play Thursday?"
        input.tap()
        input.typeText(text)
        app.buttons["chat.send"].tap()
        let retry = app.buttons["chat.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        retry.tap()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 5))
        app.buttons["chat.back"].tap()
        XCTAssertTrue(app.scrollViews["matches.inbox"].waitForExistence(timeout: 10))
        let row = app.buttons["matches.row.10000000-0000-4000-8000-000000000002"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: text).count, 1)
        XCTAssertFalse(app.staticTexts["The first hello is yours."].exists)
        let reply = app.staticTexts["After 6 works."]
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        XCTAssertLessThan(reply.frame.minX, app.staticTexts[text].frame.minX)
        let sent = XCTAttachment(screenshot: app.screenshot())
        sent.name = "Sent conversation"; sent.lifetime = .keepAlways; add(sent)
    }

    @MainActor func testReducedMotionMatchCanCloseImmediately() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-match", "--swipe-reduce-motion"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        app.buttons["swipe.like"].tap()
        let close = app.buttons["swipe.match.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 5))
    }

    @MainActor func testMatchAtAccessibilitySizeRemainsDismissible() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-match", "--long-match-name", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        app.buttons["swipe.like"].tap()
        XCTAssertTrue(app.buttons["swipe.match.close"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["swipe.match.close"].isHittable)
        let continuation = app.buttons["swipe.match.continue"]
        XCTAssertTrue(app.buttons["swipe.match.messages"].isHittable)
        XCTAssertFalse(app.scrollViews["swipe.match"].exists)
        let name = app.staticTexts["swipe.match.name"]
        XCTAssertEqual(name.label, "Demo Luis Alejandro Diaz")
        let original = name.frame
        app.swipeUp()
        XCTAssertEqual(name.frame, original)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Fixed match with long name"; capture.lifetime = .keepAlways; add(capture)
        XCTAssertTrue(continuation.isHittable)
        continuation.tap()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 5))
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
        let title = app.staticTexts["A new player to discover"]
        reveal(title, in: card)
        XCTAssertEqual(card.value as? String, original)
        let start = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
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
        toggleNavigation(app)
        XCTAssertTrue(app.buttons["tab.profile"].isHittable)
        toggleNavigation(app)
        XCTAssertFalse(app.buttons["tab.profile"].exists)
        let card = app.scrollViews["swipe.card"]
        for direction: CGFloat in [1, -1] {
            let original = card.value as? String
            XCTAssertNotNil(original)
            let title = app.staticTexts["A new player to discover"]
            // A sliver below the floating dock can still report as hittable on compact screens.
            let dockTop = app.buttons["swipe.like"].frame.minY - 24
            for _ in 0..<6 {
                if title.exists && title.frame.maxY < dockTop && title.isHittable { break }
                let origin = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
                origin.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 0, dy: -150)))
            }
            XCTAssertTrue(title.isHittable)
            XCTAssertLessThan(title.frame.maxY, dockTop)
            let y = (title.frame.midY - card.frame.minY) / card.frame.height
            let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5 - direction * 0.25, dy: y))
            let end = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + direction * 0.25, dy: y))
            start.press(forDuration: 0.1, thenDragTo: end)
            expectation(for: NSPredicate { _, _ in
                guard let next = card.value as? String else { return false }
                return next != original
            }, evaluatedWith: nil)
            waitForExpectations(timeout: 5)
        }
    }

    @MainActor func testWrappedNameAndAgeShareOneAccessibleLabel() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-long-name", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Demo Luis Diaz, 40"].waitForExistence(timeout: 10))
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Wrapped name and age"
        capture.lifetime = .keepAlways
        add(capture)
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

    @MainActor func testSlowSaveDoesNotBlockNextCardAcrossTabs() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-slow"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let original = card.value as? String
        toggleNavigation(app)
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

    @MainActor func testFloatingNavigationOverlaysScrollAndMorphsWithoutMovingCard() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-traits"]
        app.launch()
        let toggle = app.buttons["navigation.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        let initialFrame = card.frame
        XCTAssertGreaterThan(card.frame.maxY, toggle.frame.maxY)
        XCTAssertFalse(app.buttons["tab.feed"].exists)
        toggle.tap()
        XCTAssertTrue(app.buttons["tab.profile"].waitForExistence(timeout: 5))
        XCTAssertEqual(card.frame.minY, initialFrame.minY, accuracy: 0.5)
        XCTAssertEqual(card.frame.height, initialFrame.height, accuracy: 0.5)
        XCTAssertLessThan(app.buttons["swipe.pass"].frame.midY, app.buttons["swipe.like"].frame.midY)
        let positions = ["feed", "messages", "swipe", "discover", "profile"].map { app.buttons["tab." + $0].frame.midX }
        XCTAssertEqual(positions, positions.sorted())
        for name in ["feed", "messages", "swipe", "discover", "profile"] {
            XCTAssertGreaterThanOrEqual(app.buttons["tab." + name].frame.width, 44)
        }
        let bodyTitle = app.staticTexts["Similar vibe"]
        let beforeScroll = bodyTitle.frame.minY
        let clearArea = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: card.frame.midX, dy: app.buttons["swipe.pass"].frame.midY))
        clearArea.press(forDuration: 0.1, thenDragTo: clearArea.withOffset(CGVector(dx: 0, dy: -160)))
        XCTAssertLessThan(bodyTitle.frame.minY, beforeScroll)
        card.swipeUp()
        XCTAssertEqual(card.frame.minY, initialFrame.minY, accuracy: 0.5)
        XCTAssertEqual(card.frame.height, initialFrame.height, accuracy: 0.5)
        XCTAssertTrue(app.buttons["swipe.like"].isHittable)
        let expanded = XCTAttachment(screenshot: app.screenshot()); expanded.name = "Floating navigation expanded over scrolled card"; expanded.lifetime = .keepAlways; add(expanded)
        toggle.tap()
        XCTAssertFalse(app.buttons["tab.feed"].exists)
        expectation(for: NSPredicate { _, _ in abs(app.buttons["swipe.pass"].frame.midY - app.buttons["swipe.like"].frame.midY) < 1 }, evaluatedWith: nil)
        waitForExpectations(timeout: 3)
        XCTAssertEqual(card.frame.minY, initialFrame.minY, accuracy: 0.5)
        XCTAssertEqual(card.frame.height, initialFrame.height, accuracy: 0.5)
        let collapsed = XCTAttachment(screenshot: app.screenshot()); collapsed.name = "Floating navigation collapsed over scrolled card"; collapsed.lifetime = .keepAlways; add(collapsed)
    }

    @MainActor func testFractionalMatchVibePreviewUsesSuppliedLabels() {
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-traits"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        let card = app.scrollViews["swipe.card"]
        reveal(app.staticTexts["Similar vibe"], in: card)
        for label in ["Friendliness", "Competitiveness", "Playfulness", "Development example · not real reviews"] {
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", label)).firstMatch.exists)
        }
        XCTAssertTrue(app.buttons["swipe.like"].isHittable)
        toggleNavigation(app)
        XCTAssertTrue(app.buttons["tab.profile"].isHittable)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Fractional match vibe from code-derived example"
        screenshot.lifetime = .keepAlways; add(screenshot)
    }

    @MainActor private func reveal(_ element: XCUIElement, in card: XCUIElement) {
        for _ in 0..<12 {
            if element.exists && element.isHittable { return }
            let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -150)))
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor private func toggleNavigation(_ app: XCUIApplication) {
        let expanded = app.buttons["navigation.toggle"].value as? String == "Expanded"
        app.buttons["navigation.toggle"].tap()
        expectation(for: NSPredicate { _, _ in
            let gap = app.buttons["swipe.like"].frame.midY - app.buttons["swipe.pass"].frame.midY
            return abs(gap - (expanded ? 0 : 108)) < 1
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 3)
    }

}

extension SwipeTests {
    @MainActor func testSinglesProposalTools() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--swipe-fixture", "--swipe-match", "--game-tools"]
        app.launch()
        XCTAssertTrue(app.buttons["swipe.like"].waitForExistence(timeout: 10))
        app.buttons["swipe.like"].tap()
        XCTAssertTrue(app.buttons["swipe.match.messages"].waitForExistence(timeout: 8))
        app.buttons["swipe.match.messages"].tap()
        XCTAssertTrue(app.buttons["Accept"].waitForExistence(timeout: 5))
        app.buttons["Accept"].tap()
        XCTAssertTrue(app.staticTexts["Game confirmed"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Game confirmed").count, 1)
        XCTAssertTrue(app.otherElements["games.accepted.outgoing"].exists)
        XCTAssertTrue(app.otherElements["games.proposal.incoming"].exists)
        app.buttons["Reschedule"].firstMatch.tap()
        let replacement = app.textFields["games.court"]
        XCTAssertTrue(replacement.waitForExistence(timeout: 5))
        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(close.frame.width, 44)
        XCTAssertGreaterThanOrEqual(close.frame.height, 44)
        close.tap()
        XCTAssertTrue(replacement.waitForNonExistence(timeout: 5))
        app.buttons["Reschedule"].firstMatch.tap()
        XCTAssertTrue(replacement.waitForExistence(timeout: 5))
        XCTAssertEqual(replacement.value as? String, "Riverside")
        let change = app.buttons["games.submit"]
        XCTAssertTrue(change.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        change.tap()
        XCTAssertTrue(app.staticTexts["New time proposed"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Game confirmed"].exists)
        app.buttons["Cancel game"].firstMatch.tap()
        let confirm = app.buttons["games.confirmCancellation"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Cancelled"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["chat.tools"].tap()
        app.buttons["games.propose"].tap()
        let field = app.textFields["games.court"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Park Court")
        let submit = app.buttons["games.submit"]
        XCTAssertTrue(submit.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        submit.tap()
        XCTAssertTrue(app.staticTexts["Game proposed"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Park Court"].exists)
        XCTAssertFalse(app.buttons["Accept"].exists)
        XCTAssertFalse(app.buttons["tab.messages"].exists)
    }
}
