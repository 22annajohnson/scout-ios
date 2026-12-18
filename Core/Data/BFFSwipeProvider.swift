import Foundation
import ScoutDomain

/// Candidate photos and action bodies stay account-scoped and out of URL caches.
public struct BFFSwipeProvider: SwipeProviding, MatchInboxProviding {
    public let pendingStore: any SwipePendingStoring
    private let baseURL: URL
    private let session: URLSession
    private let realtime: MessageRealtime?
    private let token: @Sendable (UUID) async throws -> String
    init(baseURL: URL, session: URLSession? = nil, realtime: MessageRealtime? = nil, token: @escaping @Sendable (UUID) async throws -> String) throws {
        let loopback = ["127.0.0.1", "localhost", "::1"].contains(baseURL.host ?? "")
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && loopback),
              baseURL.host != nil, baseURL.user == nil, baseURL.password == nil,
              baseURL.query == nil, baseURL.fragment == nil else { throw ScreenFailure.configuration }
        self.realtime = realtime
        self.baseURL = baseURL; self.token = token
        self.pendingStore = KeychainSwipePendingStore(baseURL: baseURL)
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil; config.timeoutIntervalForRequest = 30; config.timeoutIntervalForResource = 45
        self.session = session ?? URLSession(configuration: config, delegate: SwipeNoRedirects(), delegateQueue: nil)
    }
    public func load(userID: UUID) async throws -> SwipeDeck {
        let (data, response) = try await send("v1/swipe/candidates", userID: userID)
        return try SwipeDeck.decode(data, userID: userID, portable: true)
            .offeringExpansion(response.value(forHTTPHeaderField: "X-Scout-Expansion-Miles"), saved: response.value(forHTTPHeaderField: "X-Scout-Radius-Miles"))
    }
    public func submit(_ mutation: SwipeMutation, userID: UUID) async throws -> SwipeReceipt {
        let (data, _) = try await send("v1/swipe/actions", userID: userID, body: JSONEncoder().encode(mutation), expanded: mutation.expandedMiles)
        return try SwipeReceipt.decode(data, userID: userID, mutation: mutation)
    }
    public func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data {
        try await request("v1/swipe/candidates/\(candidateID.uuidString.lowercased())/photos/\(photoID.uuidString.lowercased())", userID: userID, image: true)
    }
    public func matches(userID: UUID, cursor: UUID?, focus: UUID?) async throws -> MatchInboxPage {
        let data = try await request("v1/matches", userID: userID, capability: MessageWire.capability, cursor: cursor, focus: focus)
        return try MatchInboxPage.decode(data, userID: userID, portable: true, messaging: true)
    }
    public func match(_ matchID: UUID, userID: UUID) async throws -> MatchEvent {
        let data = try await request("v1/matches/\(matchID.uuidString.lowercased())", userID: userID, capability: "match-inbox-v1")
        return try MatchEvent.decodeDetail(data, userID: userID, matchID: matchID)
    }
    public func acknowledge(_ eventID: UUID, kind: MatchAcknowledgment, userID: UUID) async throws {
        let body = try JSONEncoder().encode(["kind": kind.rawValue])
        let data = try await request("v1/matches/\(eventID.uuidString.lowercased())/ack", userID: userID, body: body, capability: "match-inbox-v1")
        try MatchEvent.validateAcknowledgment(data, userID: userID, eventID: eventID, kind: kind)
    }
    public func matchPhoto(_ photoID: UUID, matchID: UUID, userID: UUID) async throws -> Data {
        try await request("v1/matches/\(matchID.uuidString.lowercased())/photos/\(photoID.uuidString.lowercased())", userID: userID, image: true, capability: "match-inbox-v1")
    }
    private func request(_ path: String, userID: UUID, body: Data? = nil, image: Bool = false, capability: String = "swipe-v1", cursor: UUID? = nil, focus: UUID? = nil) async throws -> Data {
        try await send(path, userID: userID, body: body, image: image, capability: capability, cursor: cursor, focus: focus).0
    }
    private func send(_ path: String, userID: UUID, body: Data? = nil, image: Bool = false, capability: String = "swipe-v1", cursor: UUID? = nil, focus: UUID? = nil, expanded: Int? = nil, before: Int? = nil, query: [URLQueryItem] = []) async throws -> (Data, HTTPURLResponse) {
        guard cursor == nil || focus == nil else { throw ScreenFailure.invalidResponse }
        let accessToken = try await token(userID)
        try Task.checkCancellation()
        var url = baseURL.appending(path: path)
        if let value = focus ?? cursor {
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw ScreenFailure.configuration }
            components.queryItems = [URLQueryItem(name: focus == nil ? "cursor" : "focus", value: value.uuidString.lowercased())]
            guard let paged = components.url else { throw ScreenFailure.configuration }; url = paged
        }
        if let before {
            guard (1...MessageWire.sequenceLimit).contains(before) else { throw ScreenFailure.invalidResponse }
            url.append(queryItems: [URLQueryItem(name: "before", value: String(before))])
        }
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        if path == "v1/matches", capability == MessageWire.capability, body == nil {
            request.setValue("overview-v3", forHTTPHeaderField: "X-Scout-Inbox")
        }
        if path == "v1/swipe/candidates" { request.setValue("week-v2", forHTTPHeaderField: "X-Scout-Availability") }
        if let expanded {
            guard (1...62).contains(expanded) else { throw ScreenFailure.invalidResponse }
            request.setValue("true", forHTTPHeaderField: "X-Scout-Expand")
            request.setValue(String(expanded), forHTTPHeaderField: "X-Scout-Expansion-Miles")
        }
        request.httpMethod = body == nil ? "GET" : "POST"; request.httpBody = body
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(capability, forHTTPHeaderField: "X-Scout-Capabilities")
        if !image && capability != "games-v3" && (capability != MessageWire.capability || body == nil) { request.setValue(PresentationRegistry.profile, forHTTPHeaderField: "X-Scout-Components") }
        request.setValue(image ? "image/jpeg" : "application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw ScreenFailure.invalidResponse }
        guard response.statusCode != 401 else { throw ScreenFailure.unauthorized }
        if capability == "games-v3", response.statusCode != 200 {
            switch response.statusCode {
            case 403, 404: throw GameFailure.unavailable
            case 422: throw GameFailure.invalidInput
            case 409:
                let error = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                let code = (error?["error"] as? [String: Any])?["code"] as? String
                throw code == "game_busy" ? GameFailure.busy : GameFailure.closed
            default: throw ScreenFailure.unavailable
            }
        }
        if capability == MessageWire.capability && path != "v1/matches" {
            if [403, 404].contains(response.statusCode) { throw ChatFailure.inaccessible }
            guard (200...299).contains(response.statusCode) else { throw ScreenFailure.unavailable }
        }
        guard (200...299).contains(response.statusCode) else {
            guard response.mimeType == "application/json", data.count <= 524_288 else { throw ScreenFailure.unavailable }
            if capability == "match-inbox-v1" || capability == MessageWire.capability { throw try MatchInboxServiceError.decode(data) }
            throw try SwipeServiceError.decode(data)
        }
        guard response.mimeType == (image ? "image/jpeg" : "application/json"), data.count <= (image ? 2_097_152 : 524_288) else { throw ScreenFailure.invalidResponse }
        return (data, response)
    }
}
private final class SwipeNoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) { completionHandler(nil) }
}

extension BFFSwipeProvider: ConversationProviding {
    private func messagesPath(_ matchID: UUID) -> String {
        "v1/matches/\(matchID.uuidString.lowercased())/messages"
    }
    public func history(userID: UUID, matchID: UUID, before: Int?) async throws -> ChatPage {
        let (data, _) = try await send(messagesPath(matchID), userID: userID,
            capability: MessageWire.capability, before: before)
        return try MessageWire.page(data, userID: userID, matchID: matchID, before: before)
    }
    public func sendMessage(userID: UUID, matchID: UUID, clientMessageID: UUID, text: String) async throws -> ChatMessage {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.unicodeScalars.count <= 2000 else { throw ScreenFailure.invalidResponse }
        let body = try JSONEncoder().encode(["clientMessageId": clientMessageID.uuidString.lowercased(), "text": text])
        let data = try await request(messagesPath(matchID), userID: userID, body: body, capability: MessageWire.capability)
        return try MessageWire.receipt(data, userID: userID, matchID: matchID, key: clientMessageID, text: text)
    }
    public func markRead(userID: UUID, matchID: UUID, through: Int) async throws -> Int {
        guard (1...MessageWire.sequenceLimit).contains(through) else { throw ScreenFailure.invalidResponse }
        let body = try JSONEncoder().encode(["throughSequence": through])
        let data = try await request(messagesPath(matchID) + "/read", userID: userID, body: body, capability: MessageWire.capability)
        return try MessageWire.position(data, userID: userID, matchID: matchID, through: through)
    }
}

extension BFFSwipeProvider: GameProviding {
    public func schedule(userID: UUID, matchID: UUID, command: GameCommand) async throws -> GamePage {
        var path = "v1/matches/\(matchID.uuidString.lowercased())/games"
        var query: [URLQueryItem] = []
        var body: Data?
        switch command {
        case .list: break
        case .check(let start, let minutes, let original):
            query = [.init(name: "startsAt", value: start.ISO8601Format()), .init(name: "durationMinutes", value: String(minutes))]
            if let original { query.append(.init(name: "replacingGameId", value: original.uuidString.lowercased())) }
        case .propose(let id, let start, let minutes, let court, let original):
            if let original { path += "/\(original.uuidString.lowercased())/reschedule" }
            body = try JSONSerialization.data(withJSONObject: ["gameId": id.uuidString.lowercased(),
                "startsAt": start.ISO8601Format(), "durationMinutes": minutes, "court": court], options: .sortedKeys)
        case .respond(let id, let action):
            guard action != .reschedule else { throw GameFailure.invalidInput }
            path += "/\(id.uuidString.lowercased())/\(action.rawValue)"
            body = Data()
        }
        let (data, _) = try await send(path, userID: userID, body: body, capability: "games-v3", query: query)
        return try GamePage(data: data, userID: userID, matchID: matchID)
    }
}

extension BFFSwipeProvider: MessageSignalSource {
    public func subscribe(_ subscription: MessageSubscription) -> AsyncStream<MessageSignal> {
        realtime?.stream(subscription, token: token) ?? AsyncStream { $0.finish() }
    }
}
