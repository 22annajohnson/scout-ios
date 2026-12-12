import Foundation
import ScoutDomain

/// Only allowlisted, actor-scoped requests leave this adapter. Tokens never enter view state.
public struct BFFOnboardingProvider: OnboardingProviding {
    private let baseURL: URL
    private let capability: ScreenCapability
    private let session: URLSession
    private let token: @Sendable (UUID) async throws -> String

    init(baseURL: URL, session: URLSession? = nil, capability: ScreenCapability = .onboardingPresentation, token: @escaping @Sendable (UUID) async throws -> String) throws {
        // Bearer tokens require HTTPS; loopback HTTP supports local simulator integration only.
        let loopback = ["127.0.0.1", "localhost", "::1"].contains(baseURL.host ?? "")
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && loopback),
              baseURL.host != nil, baseURL.user == nil, baseURL.password == nil,
              baseURL.query == nil, baseURL.fragment == nil else { throw ScreenFailure.configuration }
        guard capability == .onboarding || capability == .onboardingPresentation else { throw ScreenFailure.configuration }
        self.capability = capability
        self.baseURL = baseURL
        self.token = token
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 45
        self.session = session ?? URLSession(configuration: config, delegate: OnboardingNoRedirects(), delegateQueue: nil)
    }
    public func load(userID: UUID) async throws -> OnboardingSnapshot {
        try await .decode(request(path: "v1/onboarding", userID: userID), expectedUserID: userID, capability: capability, portable: capability == .onboardingPresentation)
    }
    public func submit(_ mutation: OnboardingMutation, userID: UUID) async throws -> OnboardingSnapshot {
        let data = try await request(path: "v1/onboarding/actions", method: "POST", body: mutation.encoded(), userID: userID)
        return try .decode(data, expectedUserID: userID, capability: capability, portable: capability == .onboardingPresentation)
    }
    public func upload(_ jpeg: Data, revision: Int, idempotencyKey: UUID, userID: UUID) async throws -> OnboardingPhotoReceipt {
        guard !jpeg.isEmpty, jpeg.count <= 2_097_152, revision >= 0 else { throw ScreenFailure.invalidResponse }
        let data = try await request(path: "v1/onboarding/photo", method: "PUT", body: jpeg, userID: userID,
                                    headers: ["Content-Type": "image/jpeg", "If-Match": String(revision), "Idempotency-Key": idempotencyKey.uuidString.lowercased()])
        return try .decode(data, expectedUserID: userID)
    }
    public func photo(_ photoID: UUID, userID: UUID) async throws -> Data {
        try await request(path: "v1/onboarding/photo/\(photoID.uuidString.lowercased())", userID: userID, image: true)
    }
    private func request(path: String, method: String = "GET", body: Data? = nil, userID: UUID,
                         headers: [String: String] = [:], image: Bool = false) async throws -> Data {
        let accessToken = try await token(userID)
        try Task.checkCancellation()
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method; request.httpBody = body
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(capability.rawValue, forHTTPHeaderField: "X-Scout-Capabilities")
        if capability == .onboardingPresentation && !image { request.setValue(PresentationRegistry.profile, forHTTPHeaderField: "X-Scout-Components") }
        request.setValue(image ? "image/jpeg" : "application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw ScreenFailure.invalidResponse }
        guard response.statusCode != 401 && response.statusCode != 403 else { throw ScreenFailure.unauthorized }
        guard (200...299).contains(response.statusCode) else {
            guard data.count <= 131_072, response.mimeType == "application/json" else { throw ScreenFailure.unavailable }
            throw try OnboardingServiceError.decode(data)
        }
        guard response.mimeType == (image ? "image/jpeg" : "application/json"),
              data.count <= (image ? 2_097_152 : 131_072) else { throw ScreenFailure.invalidResponse }
        return data
    }
}
private final class OnboardingNoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
