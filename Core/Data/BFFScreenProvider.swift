import Foundation
import ScoutDomain

/// Public presentation transport has no credential parameter and no shared URL cache.
public struct BFFScreenProvider: ScreenProviding {
    private let baseURL: URL
    private let capability: ScreenCapability
    private let session: URLSession
    public init(baseURL: URL, capability: ScreenCapability = .legacyAuth, session: URLSession? = nil) throws {
        let local = ["localhost", "127.0.0.1", "::1"].contains(baseURL.host ?? "")
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && local),
              baseURL.user == nil, baseURL.password == nil, baseURL.query == nil,
              baseURL.fragment == nil else { throw ScreenFailure.configuration }
        self.baseURL = baseURL
        self.capability = capability
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        self.session = session ?? URLSession(configuration: configuration)
    }

    public func loginScreen() async throws -> ScreenDocument {
        try await screen(.login)
    }
    public func screen(_ route: AuthScreenRoute) async throws -> ScreenDocument {
        guard route == .login || capability.supportsAuthFlow else { throw ScreenFailure.unsupported }
        if [.forgotPassword, .resetRequested, .newPassword, .passwordUpdated, .recoveryExpired].contains(route), capability != .recovery { throw ScreenFailure.unsupported }
        var request = URLRequest(url: baseURL.appending(path: "v1/screens/auth/\(route.rawValue)"))
        request.setValue(capability.rawValue, forHTTPHeaderField: "X-Scout-Capabilities")
        if capability == .recovery { request.setValue(PresentationRegistry.profile, forHTTPHeaderField: "X-Scout-Components") }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw ScreenFailure.invalidResponse }
            switch http.statusCode {
            case 200: break
            case 401, 403: throw ScreenFailure.unauthorized
            case 426: throw ScreenFailure.unsupported
            default: throw ScreenFailure.unavailable
            }
            guard http.mimeType == "application/json", http.expectedContentLength <= 65_536 else {
                throw ScreenFailure.invalidResponse
            }
            var data = Data()
            for try await byte in bytes {
                try Task.checkCancellation()
                guard data.count < 65_536 else { throw ScreenFailure.invalidResponse }
                data.append(byte)
            }
            return try ScreenDocument.decode(data, capability: capability, portable: capability == .recovery)
        } catch is CancellationError { throw CancellationError() }
        catch let error as ScreenFailure { throw error }
        catch { throw ScreenFailure.unavailable }
    }
}
