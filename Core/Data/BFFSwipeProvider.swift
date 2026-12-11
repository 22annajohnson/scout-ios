import Foundation
import ScoutDomain

/// Candidate photos and action bodies stay account-scoped and out of URL caches.
public struct BFFSwipeProvider: SwipeProviding {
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
        let data = try await request("v1/swipe/candidates", userID: userID)
        return try SwipeDeck.decode(data, userID: userID)
    }
    public func submit(_ mutation: SwipeMutation, userID: UUID) async throws -> SwipeReceipt {
        let data = try await request("v1/swipe/actions", userID: userID, body: JSONEncoder().encode(mutation))
        return try SwipeReceipt.decode(data, userID: userID, mutation: mutation)
    }
    public func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data {
        try await request("v1/swipe/candidates/\(candidateID.uuidString.lowercased())/photos/\(photoID.uuidString.lowercased())", userID: userID, image: true)
    }
    private func request(_ path: String, userID: UUID, body: Data? = nil, image: Bool = false) async throws -> Data {
        let accessToken = try await token(userID)
        try Task.checkCancellation()
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = body == nil ? "GET" : "POST"; request.httpBody = body
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("swipe-v1", forHTTPHeaderField: "X-Scout-Capabilities")
        request.setValue(image ? "image/jpeg" : "application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw ScreenFailure.invalidResponse }
        guard response.statusCode != 401 else { throw ScreenFailure.unauthorized }
        guard (200...299).contains(response.statusCode) else {
            guard response.mimeType == "application/json", data.count <= 524_288 else { throw ScreenFailure.unavailable }
            throw try SwipeServiceError.decode(data)
        }
        guard response.mimeType == (image ? "image/jpeg" : "application/json"), data.count <= (image ? 2_097_152 : 524_288) else { throw ScreenFailure.invalidResponse }
        return data
    }
}
private final class SwipeNoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) { completionHandler(nil) }
}
