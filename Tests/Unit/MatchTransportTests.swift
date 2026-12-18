import Foundation
import XCTest
@testable import ScoutData
import ScoutDomain

final class MatchTransportTests: XCTestCase {
    func testOnlyDisclosedPublicationOptsIntoPlayerHoursAfterRestore() async throws {
        let user = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MatchTransportProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); MatchTransportProtocol.state.reset() }
        let provider = try BFFProfileProvider(baseURL: URL(string: "https://scout.invalid")!, session: session, token: { _ in "offline" })
        MatchTransportProtocol.state.set(data: try ContractTestSupport.fixture("profile-builder"))
        for notice: Bool? in [nil, false, true] {
            let body = try ProfileMutation(expectedRevision: 1, change: .publish).encoded()
            let pending = ProfilePendingSave(payload: .section(body: body, section: nil, savedDraft: ProfileDraft()), disclosedAvailability: notice)
            let restored = try JSONDecoder().decode(ProfilePendingSave.self, from: JSONEncoder().encode(pending))
            _ = try await provider.submit(body, userID: user, disclosedAvailability: restored.disclosedAvailability == true)
            XCTAssertEqual(MatchTransportProtocol.state.request?.value(forHTTPHeaderField: "X-Scout-Availability"), notice == true ? "week-v2" : nil)
        }
    }

    func testWeekHeaderOnlyOnCandidateReadsAndLegacyDeckStillLoads() async throws {
        let user = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MatchTransportProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); MatchTransportProtocol.state.reset() }
        let provider = try BFFSwipeProvider(baseURL: URL(string: "https://scout.invalid")!, session: session, token: { _ in "offline" })
        MatchTransportProtocol.state.set(data: try ContractTestSupport.fixture("swipe-deck"))
        let deck = try await provider.load(userID: user)
        XCTAssertEqual(deck.candidates.count, 1)
        XCTAssertEqual(MatchTransportProtocol.state.request?.value(forHTTPHeaderField: "X-Scout-Availability"), "week-v2")
        MatchTransportProtocol.state.set(data: try InboxTestPayload.page(user: user, messaging: true))
        _ = try await provider.matches(userID: user, cursor: nil, focus: nil)
        XCTAssertNil(MatchTransportProtocol.state.request?.value(forHTTPHeaderField: "X-Scout-Availability"))
    }

    func testFocusCapabilityActorBoundAcknowledgmentAndNoRedirectConfiguration() async throws {
        let user = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MatchTransportProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); MatchTransportProtocol.state.reset() }
        let provider = try BFFSwipeProvider(baseURL: URL(string: "https://scout.invalid")!, session: session, token: { actor in
            guard actor == user else { throw ScreenFailure.unauthorized }; return "offline-test-token"
        })
        MatchTransportProtocol.state.set(data: try InboxTestPayload.page(user: user, messaging: true))
        _ = try await provider.matches(userID: user, cursor: nil, focus: InboxTestPayload.eventID)
        let request = try XCTUnwrap(MatchTransportProtocol.state.request)
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Scout-Inbox"), "overview-v3")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Scout-Capabilities"), "messages-v1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Scout-Components"), "presentation-tree-v1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer offline-test-token")
        XCTAssertEqual(request.url?.host, "scout.invalid")
        XCTAssertEqual(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems, [URLQueryItem(name: "focus", value: InboxTestPayload.eventID.uuidString.lowercased())])
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        let wrongAck: [String: Any] = ["version": 1, "requestId": "test", "result": ["userId": user.uuidString.lowercased(), "eventId": UUID().uuidString.lowercased(), "kind": "banner"]]
        MatchTransportProtocol.state.set(data: try JSONSerialization.data(withJSONObject: wrongAck))
        do { try await provider.acknowledge(InboxTestPayload.eventID, kind: .banner, userID: user); XCTFail("Mismatched event must fail") }
        catch { XCTAssertEqual(error as? ScreenFailure, .invalidResponse) }
        MatchTransportProtocol.state.set(data: Data(), status: 401)
        do { _ = try await provider.matches(userID: user, cursor: nil, focus: nil); XCTFail("Expired session must fail") }
        catch { XCTAssertEqual(error as? ScreenFailure, .unauthorized) }
    }
}
private final class MatchTransportState: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes = Data()
    private var status = 200
    private var recorded: URLRequest?
    var request: URLRequest? { lock.lock(); defer { lock.unlock() }; return recorded }
    func set(data: Data, status: Int = 200) { lock.lock(); defer { lock.unlock() }; bytes = data; self.status = status }
    func reply(_ request: URLRequest) -> (Data, Int) { lock.lock(); defer { lock.unlock() }; recorded = request; return (bytes, status) }
    func reset() { lock.lock(); defer { lock.unlock() }; bytes = Data(); recorded = nil; status = 200 }
}
private final class MatchTransportProtocol: URLProtocol, @unchecked Sendable {
    static let state = MatchTransportState()
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "scout.invalid" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (data, status) = Self.state.reply(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

extension MatchTransportTests {
    func testConversationPresentationAllowsOrderedPortableContentOnly() throws {
        let header = InboxTestPayload.header
        let welcome = InboxTestPayload.emptyState
        var notice: [String: Any] = ["item": "AuthNotice", "id": "notice", "version": 1,
            "parameters": ["title": "Welcome", "detail": "Say hello", "tone": "info"]]
        func stack(_ children: [[String: Any]]) -> [String: Any] {
            ["item": "Stack", "id": "welcome", "version": 1, "parameters": ["spacing": "compact"],
             "components": children]
        }
        let result = try ConversationPresentation.decode(header: header, emptyState: stack([notice, welcome]), copy: InboxTestPayload.copy)
        XCTAssertEqual(result.emptyState.children.map(\.id), ["notice", "chat.welcome"])
        XCTAssertFalse(result.header.showAvatar)
        XCTAssertFalse(result.header.showSafety)
        var unsupported = header
        var parameters = try XCTUnwrap(header["parameters"] as? [String: Any])
        parameters["showSafety"] = true
        unsupported["parameters"] = parameters
        XCTAssertThrowsError(try ConversationPresentation.decode(header: unsupported, emptyState: welcome, copy: InboxTestPayload.copy))
        XCTAssertEqual(result.header.presentation.alignment, .center)
        for bad in [stack([welcome, welcome]), stack([header]), stack([])] {
            XCTAssertThrowsError(try ConversationPresentation.decode(header: header, emptyState: bad, copy: InboxTestPayload.copy))
        }
        notice["action"] = "send"
        XCTAssertThrowsError(try ConversationPresentation.decode(header: header, emptyState: notice, copy: InboxTestPayload.copy))
        var invalid = header
        invalid["components"] = [welcome]
        XCTAssertThrowsError(try ConversationPresentation.decode(header: invalid, emptyState: welcome, copy: InboxTestPayload.copy))
        XCTAssertThrowsError(try ConversationPresentation.decode(header: nil, emptyState: welcome, copy: InboxTestPayload.copy))
        XCTAssertThrowsError(try ConversationPresentation.decode(header: header, emptyState: nil, copy: InboxTestPayload.copy))
    }

    func testChatTransportBindsConversationActorAndReceipt() async throws {
        let user = UUID(), match = UUID(), key = UUID()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MatchTransportProtocol.self]
        let session = URLSession(configuration: configuration)
        let state = MatchTransportProtocol.state
        defer { session.invalidateAndCancel(); state.reset() }
        let provider = try BFFSwipeProvider(baseURL: URL(string: "https://scout.invalid")!, session: session) { actor in
            guard actor == user else { throw ScreenFailure.unauthorized }
            return "offline"
        }
        func response(_ fields: [String: Any]) throws -> Data {
            var result = fields
            result["userId"] = user.uuidString.lowercased()
            result["matchId"] = match.uuidString.lowercased()
            return try JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "result": result])
        }
        let item: [String: Any] = ["sequence": 4, "text": "Hello", "sentAt": "2026-12-16T14:30:00.123Z",
            "clientMessageId": key.uuidString.lowercased(), "fromMe": true]
        let history = try response(["messages": [item], "nextBefore": 4, "readThrough": 2,
            "header": InboxTestPayload.header, "emptyState": InboxTestPayload.emptyState, "copy": InboxTestPayload.copy])
        state.set(data: history)
        let page = try await provider.history(userID: user, matchID: match, before: 5)
        XCTAssertEqual(page.messages.first?.text, "Hello")
        XCTAssertEqual(page.presentation.copy[.sendLabel], "Custom sendLabel")
        XCTAssertEqual(page.presentation.header.name, "Sam")
        XCTAssertEqual(page.presentation.header.presentation.secondaryForeground, .cyan)
        XCTAssertEqual(page.presentation.emptyState.component, .text("Wave hello", role: "body"))
        XCTAssertEqual(state.request?.value(forHTTPHeaderField: "X-Scout-Components"), "presentation-tree-v1")
        XCTAssertEqual(state.request?.url?.path, "/v1/matches/\(match.uuidString.lowercased())/messages")
        XCTAssertEqual(state.request?.url?.query, "before=5")
        XCTAssertEqual(state.request?.value(forHTTPHeaderField: "X-Scout-Capabilities"), "messages-v1")
        XCTAssertThrowsError(try MessageWire.page(history, userID: UUID(), matchID: match, before: nil))
        XCTAssertThrowsError(try MessageWire.page(history, userID: user, matchID: UUID(), before: nil))
        XCTAssertThrowsError(try MessageWire.page(history, userID: user, matchID: match, before: 4))
        let duplicate = try response(["messages": [item, item], "nextBefore": NSNull(), "readThrough": 2,
            "header": InboxTestPayload.header, "emptyState": InboxTestPayload.emptyState, "copy": InboxTestPayload.copy])
        XCTAssertThrowsError(try MessageWire.page(duplicate, userID: user, matchID: match, before: nil))
        let receipt = try response(["message": item])
        state.set(data: receipt)
        let sent = try await provider.sendMessage(userID: user, matchID: match, clientMessageID: key, text: "Hello")
        XCTAssertEqual(sent, page.messages.first)
        XCTAssertNil(state.request?.value(forHTTPHeaderField: "X-Scout-Components"))
        XCTAssertEqual(state.request?.httpMethod, "POST")
        XCTAssertThrowsError(try MessageWire.receipt(receipt, userID: user, matchID: match, key: UUID(), text: "Hello"))
        XCTAssertThrowsError(try MessageWire.receipt(receipt, userID: user, matchID: match, key: key, text: "Changed"))
        state.set(data: try response(["readThrough": 4]))
        let read = try await provider.markRead(userID: user, matchID: match, through: 4)
        XCTAssertEqual(read, 4)
        XCTAssertEqual(state.request?.url?.lastPathComponent, "read")
        state.set(data: Data(), status: 404)
        do { _ = try await provider.history(userID: user, matchID: match, before: nil); XCTFail() }
        catch { XCTAssertTrue(error is ChatFailure) }
    }

    @MainActor func testMessageMetadataRequiresNegotiatedFields() async throws {
        let user = UUID()
        let item: [String: Any] = ["sequence": 1, "text": "Hello", "sentAt": "2026-12-16T14:30:00Z",
            "clientMessageId": UUID().uuidString.lowercased(), "fromMe": false]
        let page = try MatchInboxPage.decode(InboxTestPayload.page(user: user, messaging: true, latest: item),
            userID: user, messaging: true)
        let event = try XCTUnwrap(page.events.first)
        XCTAssertEqual(event.latestMessage?.text, "Hello")
        XCTAssertTrue(event.unreadMessages)
        XCTAssertThrowsError(try MatchInboxPage.decode(InboxTestPayload.page(user: user), userID: user, messaging: true))
    }
}

extension MatchTransportTests {
    func testBoundGameActionsAndSlotRequests() async throws {
        let state = MatchTransportProtocol.state
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MatchTransportProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel(); state.reset() }
        let provider = try BFFSwipeProvider(baseURL: URL(string: "https://scout.invalid")!, session: session, token: { _ in "offline" })
        let user = UUID(), match = UUID(), game = UUID()
        let start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2030-01-01T11:00:00Z"))
        let copy = Dictionary(uniqueKeysWithValues: GamePage.Label.allCases.map { ($0.rawValue, $0.rawValue) })
        func payload(fromMe: Bool) throws -> Data {
            let row: [String: Any] = ["gameId": game.uuidString.lowercased(), "court":"Park", "startsAt":start.ISO8601Format(), "createdAt":"2029-12-01T11:30:00.123456Z",
                "durationMinutes":60, "fromMe":fromMe, "actions":["accept","decline"], "status":"pending", "replacesGameId":NSNull(), "remindAt":NSNull()]
            let result: [String: Any] = ["userId":user.uuidString.lowercased(), "matchId":match.uuidString.lowercased(),
                "copy":copy, "games":[row], "free":true, "busy":["2030-01-01T11:15:00Z"]]
            return try JSONSerialization.data(withJSONObject:["version":1, "requestId":"test", "result":result])
        }
        let valid = try payload(fromMe: false)
        XCTAssertThrowsError(try GamePage(data: valid, userID: UUID(), matchID: match))
        XCTAssertThrowsError(try GamePage(data: valid, userID: user, matchID: UUID()))
        XCTAssertThrowsError(try GamePage(data: payload(fromMe: true), userID: user, matchID: match))
        state.set(data: valid)
        let result = try await provider.schedule(userID: user, matchID: match, command: .check(start, 60))
        XCTAssertNotNil(result.games.first?.createdAt)
        XCTAssertTrue(result.busy.contains(start.addingTimeInterval(900)))
        XCTAssertEqual(result.games.first?.actions, [.accept, .decline])
        XCTAssertEqual(state.request?.value(forHTTPHeaderField: "X-Scout-Capabilities"), "games-v3")
        XCTAssertNil(state.request?.value(forHTTPHeaderField: "X-Scout-Components"))
        XCTAssertTrue(state.request?.url?.query?.contains("durationMinutes=60") == true)
        let original = game.uuidString.lowercased()
        _ = try await provider.schedule(userID: user, matchID: match, command: .check(start, 60, replacing: game))
        XCTAssertTrue(state.request?.url?.query?.contains("replacingGameId=" + original) == true)
        _ = try await provider.schedule(userID: user, matchID: match, command: .propose(UUID(), start, 60, "Park", replacing: game))
        XCTAssertTrue(state.request?.url?.path.hasSuffix("/games/\(original)/reschedule") == true)
        _ = try await provider.schedule(userID: user, matchID: match, command: .respond(game, .cancel))
        XCTAssertTrue(state.request?.url?.path.hasSuffix("/games/\(original)/cancel") == true)
        _ = try await provider.schedule(userID: user, matchID: match, command: .respond(game, .accept))
        XCTAssertEqual(state.request?.httpMethod, "POST")
        XCTAssertTrue(state.request?.url?.path.hasSuffix("/games/\(game.uuidString.lowercased())/accept") == true)
    }
}

extension MatchTransportTests {
    func testBroadcastRejectsUnexpectedPayloads() {
        let scope = MessageSubscription(userID: UUID())
        XCTAssertTrue(MessageRealtime.accepts(["type": "broadcast", "event": "messages_changed", "payload": ["version": 1]], for: scope))
        XCTAssertTrue(MessageRealtime.accepts(["type": "broadcast", "event": "messages_changed",
            "payload": ["version": 1, "id": "a0000000-0000-4000-8000-000000000001"]], for: scope))
        XCTAssertFalse(MessageRealtime.accepts(["type": "broadcast", "event": "other", "payload": ["version": 1]], for: scope))
        XCTAssertFalse(MessageRealtime.accepts(["type": "broadcast", "event": "messages_changed", "payload": ["version": 1, "text": "no"]], for: scope))
    }
}
