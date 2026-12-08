import Auth
import Foundation
import ScoutDomain

/// One SDK client owns refresh and Keychain storage. Only the verified UUID leaves this adapter.
public actor SupabaseSessionAuthenticator: AccountCreating {
    private let auth: AuthClient
    private let verifier: BFFSessionVerifier
    public init(projectURL: URL, publishableKey: String, backendURL: URL) throws {
        verifier = try BFFSessionVerifier(baseURL: backendURL)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 20
        let transport = URLSession(configuration: configuration)
        auth = AuthClient(configuration: .init(
            url: projectURL.appending(path: "auth/v1"), headers: ["apikey": publishableKey],
            flowType: .pkce, redirectToURL: AuthCallback.url,
            storageKey: "scout.dev.\(projectURL.host ?? "unknown").auth",
            localStorage: KeychainLocalStorage(service: "com.scout.v2.auth.development"),
            logger: nil, fetch: { try await transport.data(for: $0) }, autoRefreshToken: true))
    }

    public func signIn(email: String, password: String) async throws -> UUID {
        do {
            let session = try await auth.signIn(email: email, password: password)
            return try await verify(session)
        } catch { throw safe(error) }
    }

    public func signUp(email: String, password: String) async throws -> SignupOutcome {
        do {
            let response = try await auth.signUp(email: email, password: password, redirectTo: AuthCallback.url)
            // Providers may obfuscate existing accounts. A user-only response grants no access.
            guard let session = response.session else { return .confirmationPending }
            return .verified(try await verify(session))
        } catch { throw safe(error) }
    }

    public func resendConfirmation(email: String) async throws {
        do { try await auth.resend(email: email, type: .signup, emailRedirectTo: AuthCallback.url) }
        catch { throw safe(error) }
    }

    public func restore() async throws -> UUID? {
        do { return try await verify(auth.session) }
        catch AuthError.sessionMissing { return nil }
        catch { throw safe(error) }
    }

    public func handleCallback(_ url: URL) async throws -> UUID {
        guard AuthCallback.accepts(url) else { throw AuthenticationFailure.invalidCallback }
        do { return try await verify(auth.session(from: url)) }
        catch { throw AuthenticationFailure.invalidCallback }
    }

    public func signOut() async throws {
        // Local scope revokes this session and clears the SDK's Keychain state.
        do { try await auth.signOut(scope: .local) }
        catch { throw safe(error) }
    }

    private func verify(_ session: Session) async throws -> UUID {
        guard session.user.emailConfirmedAt != nil, !session.user.isAnonymous else {
            throw AuthenticationFailure.confirmationRequired
        }
        let userID = try await verifier.verify(accessToken: session.accessToken)
        guard userID == session.user.id else { throw AuthenticationFailure.identityMismatch }
        return userID
    }

    private func safe(_ error: Error) -> AuthenticationFailure {
        if let known = error as? AuthenticationFailure { return known }
        if let authError = error as? AuthError {
            if authError.errorCode == .weakPassword { return .weakPassword }
            if [.overEmailSendRateLimit, .overRequestRateLimit].contains(authError.errorCode) { return .rateLimited }
            if [.signupDisabled, .emailProviderDisabled].contains(authError.errorCode) { return .signupUnavailable }
            if authError.errorCode == .invalidCredentials { return .invalidCredentials }
            if authError.errorCode == .emailNotConfirmed { return .confirmationRequired }
        }
        return .unavailable
    }
}

public struct BFFSessionVerifier: Sendable {
    private let url: URL
    private let session: URLSession
    public init(baseURL: URL, session: URLSession? = nil) throws {
        let loopback = ["127.0.0.1", "localhost", "::1"].contains(baseURL.host ?? "")
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && loopback),
              baseURL.user == nil, baseURL.password == nil, baseURL.query == nil,
              baseURL.fragment == nil else { throw ScreenFailure.configuration }
        url = baseURL.appending(path: "v1/session")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15
        self.session = session ?? URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }
    public func verify(accessToken: String) async throws -> UUID {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw AuthenticationFailure.unavailable }
        guard response.statusCode != 401 && response.statusCode != 403 else { throw AuthenticationFailure.expired }
        guard response.statusCode == 200, response.mimeType == "application/json", data.count < 4_096 else {
            throw AuthenticationFailure.unavailable
        }
        struct Identity: Decodable { let userId: UUID }
        return try JSONDecoder().decode(Identity.self, from: data).userId
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
