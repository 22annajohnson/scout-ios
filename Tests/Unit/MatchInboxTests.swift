import XCTest
@testable import ScoutDomain
@testable import ScoutFeatures

@MainActor
final class MatchInboxTests: XCTestCase {
    let user = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    func testRescheduleKeepsOriginalReminderUntilAcceptance() throws {
        let original = UUID(), replacement = UUID()
        func decode(_ id: UUID, _ status: String, _ actions: [String], reminder: Bool) throws -> SinglesGame {
            let minute = id == original ? "00" : "15"
            var row: [String: Any] = [
                "gameId": id.uuidString.lowercased(), "replacesGameId": NSNull(),
                "startsAt": "2030-01-01T18:\(minute):00Z", "durationMinutes": 60,
                "court": "Demo court", "fromMe": false, "status": status, "actions": actions,
                "remindAt": NSNull(), "createdAt": "2029-12-31T12:00:00Z"
            ]
            if id == replacement { row["replacesGameId"] = original.uuidString.lowercased() }
            if reminder { row["remindAt"] = "2030-01-01T17:\(minute):00Z" }
            return try SinglesGame(row)
        }
        let booked = try decode(original, "confirmed", ["cancel"], reminder: true)
        let proposed = try decode(replacement, "pending", ["accept", "decline"], reminder: false)
        XCTAssertEqual(proposed.replacesGameID, booked.id)
        XCTAssertNil(proposed.remindAt)
        XCTAssertEqual(booked.remindAt, booked.start.addingTimeInterval(-3600))
        XCTAssertNil(try decode(original, "rescheduled", [], reminder: false).remindAt)
        let accepted = try decode(replacement, "confirmed", ["reschedule", "cancel"], reminder: true)
        XCTAssertEqual(accepted.remindAt, accepted.start.addingTimeInterval(-3600))
        XCTAssertNil(try decode(replacement, "cancelled", [], reminder: false).remindAt)
        XCTAssertThrowsError(try decode(replacement, "cancelled", [], reminder: true))
        XCTAssertThrowsError(try decode(original, "rescheduled", ["cancel"], reminder: false))
        XCTAssertThrowsError(try decode(replacement, "pending", ["reschedule"], reminder: false))
    }

    func testTerminalGameUpdateFollowsInterveningText() throws {
        for status in ["cancelled", "declined", "rescheduled"] {
            let game = try SinglesGame(["gameId": UUID().uuidString.lowercased(), "replacesGameId": NSNull(),
                "startsAt": "2030-01-01T19:00:00Z", "durationMinutes": 60, "court": "Park", "fromMe": false,
                "actions": [], "status": status, "remindAt": NSNull(),
                "createdAt": "2026-12-17T12:00:00Z", "respondedAt": "2026-12-17T12:02:00Z"] as [String: Any])
            let text = ChatMessage(clientMessageID: UUID(), sequence: 1, fromMe: false, text: "Plans changed",
                                   sentAt: try XCTUnwrap(game.createdAt).addingTimeInterval(60))
            let entries = ChatEntry.ordered([text], [game])
            XCTAssertEqual(entries.count, 2)
            XCTAssertEqual(entries.first?.id, "text-1", status)
            XCTAssertEqual(entries.last?.date, game.respondedAt, status)
        }
    }

    func testProposalAlertAndTimeline() async throws {
        let id = UUID(), match = InboxTestPayload.matchID
        let game = try SinglesGame(["gameId": id.uuidString.lowercased(), "startsAt": "2030-01-01T19:00:00Z",
            "durationMinutes": 60, "court": "Park", "fromMe": false, "actions": [], "status": "confirmed",
            "replacesGameId": NSNull(), "remindAt": NSNull(), "createdAt": "2026-12-17T12:00:00Z", "respondedAt": "2026-12-17T12:02:00Z"] as [String: Any])
        let message = ChatMessage(clientMessageID: UUID(), sequence: 1, fromMe: true, text: "Sure!",
                                  sentAt: try XCTUnwrap(game.createdAt).addingTimeInterval(60))
        let entries = ChatEntry.ordered([message], [game])
        XCTAssertEqual(entries.map(\.id), ["\(id)-false", "text-1", "\(id)-true"])
        let provider = InboxTestProvider()
        await provider.invite(id)
        let inbox = MatchInboxModel(provider: provider)
        await inbox.refresh(userID: user)
        var page = try XCTUnwrap(inbox.pages.first)
        XCTAssertEqual(inbox.proposals.first?.gameID, id)
        XCTAssertTrue(inbox.hasUnread)
        inbox.updatePreviews(page, announce: true)
        XCTAssertEqual(inbox.proposalBanner, page.invites.first?.id)
        inbox.proposalBanner = nil
        inbox.updatePreviews(page, announce: true)
        XCTAssertNil(inbox.proposalBanner)
        inbox.enter(try XCTUnwrap(page.events.first))
        page.invites = [.init(gameID: UUID(), matchID: match, start: game.start)]
        inbox.updatePreviews(page, announce: true)
        XCTAssertNil(inbox.proposalBanner)
    }

    func testIncomingPreviewDoesNotReplayOrInterruptCurrentThread() async throws {
        let inbox = MatchInboxModel(provider: InboxTestProvider())
        await inbox.refresh(userID: user)
        func page(_ sequence: Int, mine: Bool = false) throws -> MatchInboxPage {
            let latest: [String: Any] = ["sequence": sequence, "text": "Meet at seven?",
                "sentAt": "2026-12-16T14:30:00Z", "clientMessageId": UUID().uuidString.lowercased(), "fromMe": mine]
            return try MatchInboxPage.decode(InboxTestPayload.page(user: user, messaging: true, latest: latest), userID: user, messaging: true)
        }
        let first = try page(1)
        inbox.updatePreviews(first, announce: true)
        XCTAssertEqual(inbox.incoming?.message.text, "Meet at seven?")
        inbox.dismissIncoming()
        inbox.updatePreviews(first, announce: true)
        XCTAssertNil(inbox.incoming)
        inbox.enter(try XCTUnwrap(first.events.first))
        inbox.updatePreviews(try page(2), announce: true)
        XCTAssertNil(inbox.incoming)
        inbox.leaveThread()
        inbox.updatePreviews(try page(3, mine: true), announce: true)
        XCTAssertNil(inbox.incoming)
    }

    func testNewFilterWaitsForLastPageBeforeShowingEmptyState() throws {
        let page = try MatchInboxPage.decode(InboxTestPayload.page(user: user), userID: user)
        let event = try XCTUnwrap(page.events.first)
        let more = MatchInboxPage(overview: nil, userID: user, events: page.events,
                                  notifications: [], nextCursor: event.id, root: page.root, messages: page.messages)
        let partial = InboxRows(pages: [more], started: [event.matchID])
        XCTAssertFalse(partial.showEmptyNew)
        XCTAssertEqual(partial.conversations.count, 1)
        XCTAssertTrue(InboxRows(pages: [page], started: [event.matchID]).showEmptyNew)
        let fresh = InboxRows(pages: [page], started: [])
        XCTAssertEqual(fresh.starters.count, 1)
        XCTAssertFalse(fresh.showEmptyNew)
    }

    func testPinnedBackendExampleAndIndependentTreeMutations() throws {
        let data = try ContractTestSupport.fixture("match-inbox")
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let result = json["result"] as! [String: Any]
        let actor = UUID(uuidString: result["userId"] as! String)!
        let baseline = try MatchInboxPage.decode(data, userID: actor)
        XCTAssertEqual(baseline.events.count, 2)
        XCTAssertEqual(baseline.notifications.count, 1)
        let event = baseline.events[0]
        let rowID = "match." + event.id.uuidString.lowercased()
        for (key, value, failure) in [
            ("eventId", UUID().uuidString.lowercased() as Any, ScreenFailure.invalidResponse),
            ("action", ["kind": "native", "operation": "messages.send", "eventId": event.id.uuidString.lowercased()] as Any, .unsupported),
            ("name", "" as Any, .invalidResponse)
        ] {
            let changed = try ContractTestSupport.parameter(data, nodeID: rowID, key: key, value: value)
            XCTAssertThrowsError(try MatchInboxPage.decode(changed, userID: actor)) { XCTAssertEqual($0 as? ScreenFailure, failure) }
        }
        let reordered = try ContractTestSupport.edit(data, nodeID: "matches.root") { node in
            node["components"] = Array((node["components"] as! [Any]).reversed())
        }
        XCTAssertNoThrow(try MatchInboxPage.decode(reordered, userID: actor))
        let unknown = try ContractTestSupport.edit(data, nodeID: rowID) { $0["item"] = "UnknownRequiredRow" }
        XCTAssertThrowsError(try MatchInboxPage.decode(unknown, userID: actor)) { XCTAssertEqual($0 as? ScreenFailure, .unsupported) }
    }
    func testEarlierLikerBannerAcknowledgmentDoesNotMarkInboxReadAndStaleGETCannotResurrectIt() async throws {
        let provider = InboxTestProvider()
        let model = MatchInboxModel(provider: provider)
        await model.refresh(userID: user)
        let event = try XCTUnwrap(model.banner)
        XCTAssertTrue(model.isUnread(event))
        await model.acknowledge(event, kind: .banner)
        await model.refresh(userID: user)
        XCTAssertNil(model.banner)
        XCTAssertTrue(model.isUnread(event))
        await model.open(event)
        XCTAssertFalse(model.isUnread(event))
        let kinds = await provider.acks
        XCTAssertEqual(kinds, [.banner, .inbox])
    }
    func testFailedAcknowledgmentRetriesWithoutBannerReappearing() async throws {
        let provider = InboxTestProvider(failAck: true)
        let model = MatchInboxModel(provider: provider)
        await model.refresh(userID: user)
        let event = try XCTUnwrap(model.banner)
        await model.acknowledge(event, kind: .banner)
        XCTAssertNil(model.banner)
        XCTAssertNotNil(model.message)
        await model.refresh(userID: user)
        XCTAssertNil(model.banner)
        XCTAssertNil(model.message)
        let acks = await provider.acks
        XCTAssertEqual(acks, [.banner, .banner])
    }
    func testOldAccountResponseCannotPopulateNewAccount() async throws {
        let provider = InboxTestProvider(paused: true)
        let model = MatchInboxModel(provider: provider)
        let loading = Task { await model.refresh(userID: user) }
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        model.clear()
        await provider.resume()
        await loading.value
        XCTAssertTrue(model.pages.isEmpty)
        XCTAssertNil(model.banner)
        XCTAssertFalse(model.loading)
    }
    func testOffPageBannerWaitsForDeferredFocusedPageBeforeSelecting() async throws {
        let provider = InboxTestProvider(offPage: true)
        let model = MatchInboxModel(provider: provider)
        await model.refresh(userID: user)
        let event = try XCTUnwrap(model.banner)
        await provider.pauseNext()
        let refresh = Task { await model.refresh(userID: user) }
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        await model.open(event)
        XCTAssertNil(model.selectedEventID)
        XCTAssertFalse(model.pages.flatMap(\.events).contains { $0.id == event.id })
        await provider.resume()
        await refresh.value
        for _ in 0..<1000 { if model.selectedEventID == event.id { break }; await Task.yield() }
        XCTAssertEqual(model.selectedEventID, event.id)
        XCTAssertTrue(model.pages.flatMap(\.events).contains { $0.id == event.id })
        XCTAssertFalse(model.isUnread(event))
        XCTAssertNotNil(model.banner)
    }
    func testOpeningOlderMatchDoesNotFilterSubsequentRefreshes() async throws {
        let provider = InboxTestProvider(offPage: true, newerAfterFocus: true)
        let model = MatchInboxModel(provider: provider)
        await model.refresh(userID: user)
        let older = try XCTUnwrap(model.banner)
        await model.open(older)
        XCTAssertEqual(model.selectedEventID, older.id)
        await model.refresh(userID: user)
        let focuses = await provider.focuses
        XCTAssertTrue(focuses.contains(older.id))
        XCTAssertNil(focuses.last!)
        XCTAssertEqual(model.pages.flatMap(\.events).map(\.id), [InboxTestProvider.newerID], "Newer B must not remain hidden behind A’s focused range")
    }
    func testClosedEventIdentityAndActionBoundaries() throws {
        let valid = try InboxTestPayload.page(user: user)
        XCTAssertEqual(try MatchInboxPage.decode(valid, userID: user).events.count, 1)
        for mutation in 0..<5 {
            var envelope = try JSONSerialization.jsonObject(with: valid) as! [String: Any]
            var result = envelope["result"] as! [String: Any]
            var events = result["events"] as! [[String: Any]]
            switch mutation {
            case 0: events[0]["peerCandidateId"] = user.uuidString.lowercased()
            case 1: events[0]["celebrationPending"] = true
            case 2: events[0]["photoId"] = "not-an-id"
            case 3: events[0]["unexpected"] = true
            default: result["nextCursor"] = UUID().uuidString.lowercased()
            }
            result["events"] = events; envelope["result"] = result
            XCTAssertThrowsError(try MatchInboxPage.decode(JSONSerialization.data(withJSONObject: envelope), userID: user)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
        }
        XCTAssertThrowsError(try MatchInboxPage.decode(valid, userID: UUID())) { XCTAssertEqual($0 as? ScreenFailure, .unauthorized) }
    }
}

enum InboxTestPayload {
    static var copy: [String: String] {
        Dictionary(uniqueKeysWithValues: ConversationCopy.Key.allCases.map { ($0.rawValue, "Custom " + $0.rawValue) })
    }
    static var header: [String: Any] {
        ["item": "ConversationHeader", "id": "chat.header", "version": 1,
         "parameters": ["name": "Sam", "subtitle": "Your partner", "backLabel": "Inbox",
                        "showAvatar": false, "showSafety": false],
         "presentation": ["secondaryForeground": "accent.cyan", "alignment": "center"]]
    }
    static var emptyState: [String: Any] {
        ["item": "Text", "id": "chat.welcome", "version": 1, "parameters": ["role": "body", "text": "Wave hello"]]
    }

    static let eventID = UUID(uuidString: "60000000-0000-4000-8000-000000000001")!
    static let matchID = UUID(uuidString: "50000000-0000-4000-8000-000000000001")!
    static let peerID = UUID(uuidString: "20000000-0000-4000-8000-000000000001")!
    static func event(peer: UUID = peerID, celebration: Bool = false) -> [String: Any] {
        ["eventId": eventID.uuidString.lowercased(), "matchId": matchID.uuidString.lowercased(), "peerCandidateId": peer.uuidString.lowercased(), "createdAt": "2026-12-12T12:00:00Z", "unread": true, "bannerPending": !celebration, "celebrationPending": celebration, "available": true, "photoId": NSNull(), "banner": celebration ? NSNull() : ["category": "NEW MATCH", "title": "New match", "detail": "You both want to play.", "openLabel": "View matches", "dismissLabel": "Dismiss"]]
    }
    static func detail(user: UUID, peer: UUID = peerID, celebration: Bool = true) throws -> MatchEvent {
        try MatchEvent.decodeDetail(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "result": ["userId": user.uuidString.lowercased(), "event": event(peer: peer, celebration: celebration)]]), userID: user, matchID: matchID)
    }
    static func page(user: UUID, messaging: Bool = false, latest: [String: Any]? = nil) throws -> Data {
        var item = event()
        if messaging {
            item["latestMessage"] = (latest as Any?) ?? NSNull()
            item["unreadMessages"] = latest != nil
        }
        let row: [String: Any] = ["item": "MatchRow", "id": "match.row", "version": 1, "parameters": ["eventId": eventID.uuidString.lowercased(), "name": "Example", "preview": "You matched.", "context": "New match", "timeLabel": "Now", "accessibilityLabel": "Example, new match", "action": ["kind": "native", "operation": "matches.open", "eventId": eventID.uuidString.lowercased()]]]
        let root: [String: Any] = ["item": "MatchInbox", "id": "match.inbox", "version": 1, "parameters": ["requiredNativeState": "sessionVerified"], "components": [row]]
        let screen: [String: Any] = ["version": 1, "requestId": "test", "template": ["id": "matches", "revision": 1], "components": [root]]
        let result: [String: Any] = ["userId": user.uuidString.lowercased(), "events": [item], "notifications": [item], "nextCursor": NSNull(), "screen": screen, "messages": Dictionary(uniqueKeysWithValues: MatchMessage.allCases.map { ($0.rawValue, $0.fallback) })]
        return try JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "result": result])
    }
}
private actor InboxTestProvider: MatchInboxProviding, ConversationProviding {
    var inviteID: UUID?
    func invite(_ id: UUID) { inviteID = id }
    var attempts: [UUID] = []
    var saved: [UUID: ChatMessage] = [:]
    var revoked = false
    func revoke() { revoked = true }
    func seed(_ message: ChatMessage, matchID: UUID) { saved[matchID] = message }
    private var timeline: [ChatMessage] = []
    func populateHistory(_ count: Int) {
        timeline = (1...count).map {
            ChatMessage(clientMessageID: UUID(), sequence: $0, fromMe: false, text: "Message", sentAt: Date())
        }
    }
    func history(userID: UUID, matchID: UUID, before: Int?) async throws -> ChatPage {
        if revoked { throw ChatFailure.inaccessible }
        let items = timeline.isEmpty ? (saved[matchID].map { [$0] } ?? []) : timeline.filter { $0.sequence < (before ?? Int.max) }
        let page = Array(items.suffix(30))
        return try ChatPage(messages: page, nextBefore: items.count > 30 ? page.first?.sequence : nil, readThrough: 0,
            presentation: ConversationPresentation.decode(header: InboxTestPayload.header, emptyState: InboxTestPayload.emptyState, copy: InboxTestPayload.copy))
    }
    func sendMessage(userID: UUID, matchID: UUID, clientMessageID: UUID, text: String) async throws -> ChatMessage {
        if !timeline.isEmpty {
            let receipt = ChatMessage(clientMessageID: clientMessageID, sequence: timeline.count + 1,
                                      fromMe: true, text: text, sentAt: Date())
            timeline.append(receipt)
            return receipt
        }
        attempts.append(clientMessageID)
        if let receipt = saved[matchID] { return receipt }
        saved[matchID] = ChatMessage(clientMessageID: clientMessageID, sequence: 1, fromMe: true, text: text, sentAt: Date())
        throw URLError(.timedOut)
    }
    func markRead(userID: UUID, matchID: UUID, through: Int) async throws -> Int { through }

    var acks: [MatchAcknowledgment] = []
    var focuses: [UUID?] = []
    var failAck: Bool
    var paused: Bool
    let offPage: Bool
    let newerAfterFocus: Bool
    static let newerID = UUID(uuidString: "60000000-0000-4000-8000-000000000002")!
    var waiting = false
    var continuation: CheckedContinuation<Void, Never>?
    init(failAck: Bool = false, paused: Bool = false, offPage: Bool = false, newerAfterFocus: Bool = false) { self.failAck = failAck; self.paused = paused; self.offPage = offPage; self.newerAfterFocus = newerAfterFocus }
    func pauseNext() { paused = true }
    func matches(userID: UUID, cursor: UUID?, focus: UUID?) async throws -> MatchInboxPage {
        focuses.append(focus)
        if let inviteID {
            let data = try InboxTestPayload.page(user: userID, messaging: true)
            var payload = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            var result = payload["result"] as! [String: Any]
            result["invites"] = [["gameId": inviteID.uuidString.lowercased(),
                                  "matchId": InboxTestPayload.matchID.uuidString.lowercased(),
                                  "startsAt": "2030-01-01T19:00:00Z"]]
            payload["result"] = result
            return try MatchInboxPage.decode(JSONSerialization.data(withJSONObject: payload), userID: userID, messaging: true)
        }
        if let item = saved[InboxTestPayload.matchID] {
            let latest: [String: Any] = ["sequence": item.sequence, "text": item.text,
                "sentAt": item.sentAt.ISO8601Format(), "clientMessageId": item.clientMessageID.uuidString.lowercased(),
                "fromMe": item.fromMe]
            return try MatchInboxPage.decode(InboxTestPayload.page(user: userID, messaging: true, latest: latest),
                                             userID: userID, messaging: true)
        }
        if paused { paused = false; await withCheckedContinuation { continuation = $0; waiting = true } }
        let data = try InboxTestPayload.page(user: userID)
        if offPage && focus == nil {
            var envelope = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            var result = envelope["result"] as! [String: Any]
            if newerAfterFocus && focuses.contains(InboxTestPayload.eventID) {
                let replacement = String(data: data, encoding: .utf8)!.replacingOccurrences(of: InboxTestPayload.eventID.uuidString.lowercased(), with: Self.newerID.uuidString.lowercased())
                var latest = try JSONSerialization.jsonObject(with: Data(replacement.utf8)) as! [String: Any]
                var latestResult = latest["result"] as! [String: Any]
                latestResult["notifications"] = result["notifications"]
                latest["result"] = latestResult
                return try MatchInboxPage.decode(JSONSerialization.data(withJSONObject: latest), userID: userID)
            }
            result["events"] = []
            var screen = result["screen"] as! [String: Any]
            var roots = screen["components"] as! [[String: Any]]
            roots[0]["components"] = [["item": "Text", "id": "empty", "version": 1, "parameters": ["text": "Other matches", "role": "body"]]]
            screen["components"] = roots; result["screen"] = screen; envelope["result"] = result
            return try MatchInboxPage.decode(JSONSerialization.data(withJSONObject: envelope), userID: userID)
        }
        return try MatchInboxPage.decode(data, userID: userID)
    }
    func match(_ matchID: UUID, userID: UUID) async throws -> MatchEvent { try InboxTestPayload.detail(user: userID) }
    func acknowledge(_ eventID: UUID, kind: MatchAcknowledgment, userID: UUID) async throws {
        acks.append(kind)
        if failAck { failAck = false; throw ScreenFailure.unavailable }
    }
    func matchPhoto(_ photoID: UUID, matchID: UUID, userID: UUID) async throws -> Data { throw ScreenFailure.unavailable }
    func resume() { continuation?.resume(); continuation = nil; waiting = false }
}

extension MatchInboxTests {
    func testReadDotAdvancesOnlyThroughVisibleTextOfOpenedMatch() async throws {
        let provider = InboxTestProvider()
        let inbox = MatchInboxModel(provider: provider)
        await inbox.refresh(userID: user)
        func event(sequence: Int) throws -> MatchEvent {
            let item: [String: Any] = ["sequence": sequence, "text": "Hello", "sentAt": "2026-12-16T14:30:00Z",
                "clientMessageId": UUID().uuidString.lowercased(), "fromMe": false]
            return try XCTUnwrap(MatchInboxPage.decode(InboxTestPayload.page(user: user, messaging: true, latest: item),
                userID: user, messaging: true).events.first)
        }
        let first = try event(sequence: 1)
        await provider.seed(try XCTUnwrap(first.latestMessage), matchID: first.matchID)
        await inbox.open(first)
        XCTAssertTrue(inbox.isUnread(first))
        inbox.enter(first)
        let thread = try XCTUnwrap(inbox.thread?.model)
        await thread.refresh()
        await thread.read(through: 2)
        XCTAssertEqual(thread.readThrough, 0)
        await thread.read(through: 1)
        inbox.leaveThread()
        XCTAssertFalse(inbox.isUnread(first))
        XCTAssertTrue(inbox.isUnread(try event(sequence: 2)))
    }

    func testConversationCopyRequiresCompleteCatalog() throws {
        let values = InboxTestPayload.copy
        XCTAssertEqual(try ConversationCopy.decode(values)[.placeholder], "Custom placeholder")
        for key in values.keys {
            var missing = values
            missing[key] = nil
            XCTAssertThrowsError(try ConversationCopy.decode(missing))
        }
    }

    func testEmptyThreadCanPageAfterMissingMoreThanOnePage() async throws {
        let provider = InboxTestProvider()
        let thread = ConversationModel(userID: user, matchID: UUID(), provider: provider)
        await thread.refresh()
        XCTAssertTrue(thread.messages.isEmpty)
        await provider.populateHistory(31)
        await thread.refresh()
        XCTAssertEqual(thread.before, 2)
        await thread.refresh(older: true)
        XCTAssertEqual(thread.messages.map(\.sequence), Array(1...31))
        XCTAssertNil(thread.before)

        // Refreshing the newest window must not reset completed pagination.
        await thread.refresh()
        XCTAssertNil(thread.before)
        XCTAssertEqual(thread.messages.count, 31)
    }

    func testRecentReceiptDoesNotHideMissingHistory() async throws {
        let provider = InboxTestProvider()
        let thread = ConversationModel(userID: user, matchID: UUID(), provider: provider)
        await provider.populateHistory(1)
        await thread.refresh()
        await provider.populateHistory(32)
        thread.draft = "Still here"
        await thread.send()
        XCTAssertEqual(thread.messages.last?.sequence, 33)
        await thread.refresh()
        XCTAssertEqual(thread.before, 4)
        await thread.refresh(older: true)
        XCTAssertEqual(thread.messages.map(\.sequence), Array(1...33))
        XCTAssertNil(thread.before)
    }

    func testThreadRetryUsesSameKeyAndHistoryRestoresOneCopy() async throws {
        let provider = InboxTestProvider()
        let match = UUID()
        let thread = ConversationModel(userID: user, matchID: match, provider: provider)
        await thread.refresh()
        thread.draft = "  "
        XCTAssertFalse(thread.canSend)
        thread.draft = String(repeating: "a", count: 2001)
        XCTAssertFalse(thread.canSend)
        thread.draft = "After 6 works"
        await thread.send()
        let pending = try XCTUnwrap(thread.pending)
        guard case .failed = thread.delivery else { return XCTFail("Expected retryable delivery") }
        await thread.retry()
        let attempts = await provider.attempts
        XCTAssertEqual(attempts, [pending.id, pending.id])
        XCTAssertNil(thread.pending)
        await thread.refresh()
        XCTAssertEqual(thread.messages.map(\.text), ["After 6 works"])
        let restored = ConversationModel(userID: user, matchID: match, provider: provider)
        await restored.refresh()
        XCTAssertEqual(restored.messages, thread.messages)
        await restored.read(through: 1)
        XCTAssertEqual(restored.readThrough, 1)
        let other = ConversationModel(userID: user, matchID: UUID(), provider: provider)
        await other.refresh()
        XCTAssertEqual(other.readThrough, 0)
        XCTAssertTrue(other.messages.isEmpty)
    }

    func testThreadClearsOnAccessLossAndAccountChange() async throws {
        let provider = InboxTestProvider()
        let inbox = MatchInboxModel(provider: provider)
        await inbox.refresh(userID: user)
        let event = try XCTUnwrap(inbox.pages.first?.events.first)
        inbox.enter(event)
        let first = try XCTUnwrap(inbox.thread?.model)
        await first.refresh()
        first.draft = "private"
        await first.send()
        await first.refresh()
        XCTAssertEqual(first.messages.count, 1)
        XCTAssertNil(first.pending)
        await provider.revoke()
        await first.refresh()
        XCTAssertEqual(first.access, .unavailable)
        XCTAssertTrue(first.messages.isEmpty)
        inbox.leaveThread()
        inbox.enter(event)
        let second = try XCTUnwrap(inbox.thread?.model)
        second.draft = "private draft"
        inbox.leaveThread()
        await inbox.refresh(userID: UUID())
        XCTAssertEqual(second.access, .closed)
        XCTAssertTrue(second.draft.isEmpty)
        XCTAssertNil(inbox.thread)
    }
}

private actor LostGameResponse: GameProviding {
    private(set) var requests: [GameCommand] = []
    func schedule(userID: UUID, matchID: UUID, command: GameCommand) async throws -> GamePage {
        requests.append(command)
        throw ScreenFailure.unavailable
    }
}

extension MatchInboxTests {
    func testOffGridRescheduleUsesVisibleQuarterHoursForBusyChecks() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let original = try XCTUnwrap(calendar.date(from: DateComponents(year: 2030, month: 5, day: 12, hour: 19, minute: 7)))
        let start = GameSlots.rescheduleStart(original)
        XCTAssertEqual(start, original.addingTimeInterval(8 * 60))
        XCTAssertEqual(GameSlots.rescheduleStart(start), start)
        let slots = GameSlots.day(containing: start, calendar: calendar)
        XCTAssertTrue(slots.contains(start))
        XCTAssertTrue(slots.contains(start.addingTimeInterval(-900)))
    }

    func testQuarterHourStartsIncludeEveningsAndRespectClockChanges() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        for (month, day, count) in [(3, 8, 92), (11, 1, 100), (12, 17, 96)] {
            let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
            let slots = GameSlots.day(containing: date, calendar: calendar)
            XCTAssertEqual(slots.count, count)
            XCTAssertEqual(Set(slots).count, count)
            for hour in [19, 20] {
                XCTAssertEqual(slots.filter { calendar.component(.hour, from: $0) == hour }
                    .map { calendar.component(.minute, from: $0) }, [0, 15, 30, 45])
            }
            XCTAssertEqual(GameSlots.roundUp(date.addingTimeInterval(60)), slots[1])
        }
    }

    func testProposalRetryRetainsIdentityAndStopsOnClear() async throws {
        let provider = LostGameResponse()
        let tools = GameTools(provider, userID: user, matchID: UUID())
        let original = GameCommand.propose(UUID(), Date(), 60, "Park")
        await tools.perform(original)
        guard case .failed(let retry, .saveFailed) = tools.state else { return XCTFail("Expected retry") }
        await tools.perform(.propose(UUID(), Date(), 60, "Park"))
        await tools.perform(retry)
        tools.clear()
        await tools.perform(original)
        let requests = await provider.requests
        XCTAssertEqual(requests, [original, original])
    }
}

extension MatchInboxTests {
    func testOverviewStylesAreScopedAndBounded() throws {
        var copy: [String: Any] = ["all": "All", "newMatches": "New", "startChat": "Start", "conversations": "Chats",
                                   "updates": "Updates", "emptyNew": "Empty"]
        XCTAssertTrue(try InboxOverviewCopy(copy).styles.isEmpty)
        copy["dismissLabel"] = "Close alert"
        copy["styles"] = ["selectedFilter": ["foreground": "accent.blue", "cornerRadius": 8],
                          "messageBanner": ["spacing": 20, "secondarySize": 16]]
        let decoded = try InboxOverviewCopy(copy)
        XCTAssertEqual(decoded.styles[.selectedFilter]?.tokens.foreground, .blue)
        XCTAssertNil(decoded.styles[.filter])
        XCTAssertEqual(decoded.styles[.messageBanner]?.secondarySize, 16)
        XCTAssertEqual(decoded.dismissLabel, "Close alert")
        for bad in [["fontSize": 31], ["spacing": 5], ["cornerRadius": -1], ["fontSize": true], ["background": "url"]] as [[String: Any]] {
            copy["styles"] = ["filter": bad]
            XCTAssertThrowsError(try InboxOverviewCopy(copy))
        }
    }
}

@MainActor private final class FakeSignals: MessageSignalSource {
    let channel = AsyncStream<MessageSignal>.makeStream(bufferingPolicy: .bufferingNewest(1))
    func subscribe(_ subscription: MessageSubscription) -> AsyncStream<MessageSignal> { channel.stream }
    func emit(_ signal: MessageSignal) { channel.continuation.yield(signal) }
}

extension MatchInboxTests {
    func testPrivateMessageSignalScope() {
        let key = MessageSubscription(userID: user)
        let valid = Data(#"{"version":1}"#.utf8)
        XCTAssertTrue(key.accepts(topic: key.topic, event: "messages_changed", payload: valid))
        XCTAssertFalse(key.accepts(topic: MessageSubscription(userID: UUID()).topic, event: key.event, payload: valid))
        XCTAssertFalse(key.accepts(topic: key.topic, event: "other", payload: valid))
        for raw in [#"{"version":true}"#, #"{"version":2}"#, #"{"version":1,"text":"private"}"#] {
            XCTAssertFalse(key.accepts(topic: key.topic, event: key.event, payload: Data(raw.utf8)))
        }
    }

    func testReconnectAndMessageBurstRefreshOnlyAuthorizedData() async throws {
        let provider = InboxTestProvider()
        let model = MatchInboxModel(provider: provider)
        let source = FakeSignals()
        await model.refresh(userID: user)
        model.listen(userID: user, source: source)
        defer { model.clear() }
        func seed(_ sequence: Int) async {
            await provider.seed(ChatMessage(clientMessageID: UUID(), sequence: sequence, fromMe: false,
                text: "Hello", sentAt: Date()), matchID: InboxTestPayload.matchID)
        }
        await seed(1)
        for _ in 0..<20 { source.emit(.changed) }
        for _ in 0..<100 where model.incoming == nil { try await Task.sleep(for: .milliseconds(20)) }
        let notice = try XCTUnwrap(model.incoming)
        XCTAssertTrue(model.isUnread(notice.event))
        let count = await provider.focuses.count
        XCTAssertEqual(count, 2)
        model.dismissIncoming()
        source.emit(.connected)
        for _ in 0..<100 {
            if await provider.focuses.count > count && !model.loading { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let reconnected = await provider.focuses.count
        XCTAssertEqual(reconnected, 3)
        XCTAssertNil(model.incoming)
        model.enter(notice.event)
        await seed(2)
        source.emit(.changed)
        for _ in 0..<100 where model.thread?.model.messages.last?.sequence != 2 {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(model.thread?.model.messages.last?.sequence, 2)
        XCTAssertNil(model.incoming)
    }

    func testLateSignalCannotRestoreSignedOutOrPreviousAccount() async throws {
        let provider = InboxTestProvider()
        let model = MatchInboxModel(provider: provider)
        let old = FakeSignals(), new = FakeSignals()
        await model.refresh(userID: user)
        model.listen(userID: user, source: old)
        await provider.pauseNext()
        old.emit(.changed)
        for _ in 0..<100 {
            if await provider.waiting { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let paused = await provider.waiting
        XCTAssertTrue(paused)
        let other = UUID()
        await model.refresh(userID: other)
        await provider.resume()
        old.emit(.changed)
        model.listen(userID: other, source: new)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(model.pages.first?.userID, other)
        model.clear()
        new.emit(.connected)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertTrue(model.pages.isEmpty)
        let calls = await provider.focuses.count
        XCTAssertEqual(calls, 3)
    }
}

extension MatchInboxTests {
    func testCommitDuringRefreshIsNotDroppedAndBackgroundStopsDelivery() async throws {
        let provider = InboxTestProvider()
        let model = MatchInboxModel(provider: provider)
        let source = FakeSignals()
        await model.refresh(userID: user)
        model.listen(userID: user, source: source)
        await provider.pauseNext()
        source.emit(.changed)
        for _ in 0..<100 {
            if await provider.waiting { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let paused = await provider.waiting
        XCTAssertTrue(paused)
        source.emit(.changed)
        await provider.resume()
        for _ in 0..<100 {
            if await provider.focuses.count == 3 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        model.stopListening()
        source.emit(.connected)
        try await Task.sleep(for: .milliseconds(250))
        let calls = await provider.focuses.count
        XCTAssertEqual(calls, 3)
    }
}

extension MatchInboxTests {
    func testRepeatedClockTimesHaveDistinctOffsetsOnlyWhenNeeded() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        for (month, day, count) in [(3, 8, 0), (11, 1, 8), (12, 17, 0)] {
            let midnight = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
            let slots = GameSlots.day(containing: midnight, calendar: calendar)
            let offsets = GameSlots.repeatedOffsets(slots, calendar: calendar)
            XCTAssertEqual(offsets.count, count)
            guard count > 0 else { continue }
            for index in 4...7 {
                XCTAssertEqual(calendar.component(.hour, from: slots[index]), 1)
                XCTAssertEqual(calendar.component(.hour, from: slots[index+4]), 1)
                XCTAssertNotEqual(try XCTUnwrap(offsets[slots[index]]), try XCTUnwrap(offsets[slots[index+4]]))
            }
        }
    }
}
