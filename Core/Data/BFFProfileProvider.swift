import Foundation
import ScoutDomain

/// Private profile state and photos use the verified account; presentation never supplies a URL.
public struct BFFProfileProvider: ProfileProviding {
    private let baseURL: URL
    private let session: URLSession
    private let token: @Sendable (UUID) async throws -> String
    init(baseURL: URL, session: URLSession? = nil, token: @escaping @Sendable (UUID) async throws -> String) throws {
        let loopback = ["127.0.0.1", "localhost", "::1"].contains(baseURL.host ?? "")
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && loopback),
              baseURL.host != nil, baseURL.user == nil, baseURL.password == nil,
              baseURL.query == nil, baseURL.fragment == nil else { throw ScreenFailure.configuration }
        self.baseURL = baseURL; self.token = token
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil; config.timeoutIntervalForRequest = 30; config.timeoutIntervalForResource = 45
        self.session = session ?? URLSession(configuration: config, delegate: ProfileNoRedirects(), delegateQueue: nil)
    }
    public func load(userID: UUID) async throws -> ProfileSnapshot {
        try await .decode(request(path: "v1/profile", userID: userID), userID: userID)
    }
    public func saveRadius(_ change: ProfileRadiusChange, userID: UUID) async throws -> ProfileSnapshot {
        guard (1...62).contains(change.radiusMiles) else { throw ScreenFailure.invalidResponse }
        let body = try JSONEncoder().encode(change)
        let data = try await request(path: "v1/profile/radius", method: "POST", body: body, userID: userID)
        return try .decode(data, userID: userID)
    }
    public func submit(_ body: Data, userID: UUID, disclosedAvailability: Bool) async throws -> ProfileSnapshot {
        guard !body.isEmpty, body.count <= 65_536 else { throw ScreenFailure.invalidResponse }
        var headers: [String: String] = [:]
        if disclosedAvailability {
            let action = try JSONSerialization.jsonObject(with: body) as? [String: Any]
            guard action?["operation"] as? String == "publish" else { throw ScreenFailure.invalidResponse }
            headers["X-Scout-Availability"] = "week-v2"
        }
        let data = try await request(path: "v1/profile/actions", method: "POST", body: body, userID: userID, headers: headers)
        return try .decode(data, userID: userID)
    }
    public func upload(_ jpeg: Data, replacing: UUID?, revision: Int, idempotencyKey: UUID, userID: UUID) async throws -> ProfileSnapshot {
        guard !jpeg.isEmpty, jpeg.count <= 2_097_152, revision >= 0 else { throw ScreenFailure.invalidResponse }
        let data = try await request(path: "v1/profile/photos", method: "PUT", body: jpeg, userID: userID, replacing: replacing,
            headers: ["Content-Type": "image/jpeg", "If-Match": String(revision), "Idempotency-Key": idempotencyKey.uuidString.lowercased()])
        return try .decode(data, userID: userID)
    }
    public func photo(_ photoID: UUID, userID: UUID) async throws -> Data {
        try await request(path: "v1/profile/photos/\(photoID.uuidString.lowercased())", userID: userID, image: true)
    }
    private func request(path: String, method: String = "GET", body: Data? = nil, userID: UUID, replacing: UUID? = nil,
                         headers: [String: String] = [:], image: Bool = false) async throws -> Data {
        let accessToken = try await token(userID)
        try Task.checkCancellation()
        var url = baseURL.appending(path: path)
        if let replacing {
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw ScreenFailure.configuration }
            components.queryItems = [.init(name: "replacePhotoId", value: replacing.uuidString.lowercased())]
            guard let result = components.url else { throw ScreenFailure.configuration }; url = result
        }
        var request = URLRequest(url: url)
        request.httpMethod = method; request.httpBody = body; request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("profile-builder-v1", forHTTPHeaderField: "X-Scout-Capabilities")
        request.setValue(PresentationRegistry.profile, forHTTPHeaderField: "X-Scout-Components")
        request.setValue(image ? "image/jpeg" : "application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw ScreenFailure.invalidResponse }
        guard response.statusCode != 401 && response.statusCode != 403 else { throw ScreenFailure.unauthorized }
        guard (200...299).contains(response.statusCode) else {
            guard data.count <= 65_536, response.mimeType == "application/json" else { throw ScreenFailure.unavailable }
            throw try ProfileServiceError.decode(data)
        }
        guard response.mimeType == (image ? "image/jpeg" : "application/json"), data.count <= (image ? 2_097_152 : 1_048_576) else { throw ScreenFailure.invalidResponse }
        return data
    }
}
private final class ProfileNoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) { completionHandler(nil) }
}
