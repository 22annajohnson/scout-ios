import Foundation
import ScoutDomain

/// Candidate photos and action bodies stay account-scoped and out of URL caches.
public struct BFFSwipeProvider: SwipeProviding, MatchInboxProviding {
    public let pendingStore: any SwipePendingStoring
    private let baseURL: URL
    private let session: URLSession
    private let token: @Sendable (UUID) async throws -> String
    init(baseURL: URL, session: URLSession? = nil, token: @escaping @Sendable (UUID) async throws -> String) throws {
        let loopback = ["127.0.0.1", "localhost", "::1"].contains(baseURL.host ?? "")
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && loopback),
              baseURL.host != nil, baseURL.user == nil, baseURL.password == nil,
              baseURL.query == nil, baseURL.fragment == nil else { throw ScreenFailure.configuration }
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
    public func loadExpanded(userID: UUID, miles: Int) async throws -> SwipeDeck {
        let (data, _) = try await send("v1/swipe/candidates", userID: userID, expanded: miles)
        return try SwipeDeck.decode(data, userID: userID, portable: true)
    }
    public func submit(_ mutation: SwipeMutation, userID: UUID) async throws -> SwipeReceipt {
        let (data, _) = try await send("v1/swipe/actions", userID: userID, body: JSONEncoder().encode(mutation), expanded: mutation.expandedMiles)
        return try SwipeReceipt.decode(data, userID: userID, mutation: mutation)
    }
    public func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data {
        try await request("v1/swipe/candidates/\(candidateID.uuidString.lowercased())/photos/\(photoID.uuidString.lowercased())", userID: userID, image: true)
    }
    public func matches(userID: UUID, cursor: UUID?, focus: UUID?) async throws -> MatchInboxPage {
        let data = try await request("v1/matches", userID: userID, capability: "match-inbox-v1", cursor: cursor, focus: focus)
        return try MatchInboxPage.decode(data, userID: userID, portable: true)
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
    private func send(_ path: String, userID: UUID, body: Data? = nil, image: Bool = false, capability: String = "swipe-v1", cursor: UUID? = nil, focus: UUID? = nil, expanded: Int? = nil) async throws -> (Data, HTTPURLResponse) {
        guard cursor == nil || focus == nil else { throw ScreenFailure.invalidResponse }
        let accessToken = try await token(userID)
        try Task.checkCancellation()
        var url = baseURL.appending(path: path)
        if let value = focus ?? cursor {
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw ScreenFailure.configuration }
            components.queryItems = [URLQueryItem(name: focus == nil ? "cursor" : "focus", value: value.uuidString.lowercased())]
            guard let paged = components.url else { throw ScreenFailure.configuration }; url = paged
        }
        var request = URLRequest(url: url)
        if let expanded {
            guard (1...62).contains(expanded) else { throw ScreenFailure.invalidResponse }
            request.setValue("true", forHTTPHeaderField: "X-Scout-Expand")
            request.setValue(String(expanded), forHTTPHeaderField: "X-Scout-Expansion-Miles")
        }
        request.httpMethod = body == nil ? "GET" : "POST"; request.httpBody = body
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(capability, forHTTPHeaderField: "X-Scout-Capabilities")
        if !image { request.setValue(PresentationRegistry.profile, forHTTPHeaderField: "X-Scout-Components") }
        request.setValue(image ? "image/jpeg" : "application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw ScreenFailure.invalidResponse }
        guard response.statusCode != 401 else { throw ScreenFailure.unauthorized }
        guard (200...299).contains(response.statusCode) else {
            guard response.mimeType == "application/json", data.count <= 524_288 else { throw ScreenFailure.unavailable }
            if capability == "match-inbox-v1" { throw try MatchInboxServiceError.decode(data) }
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
