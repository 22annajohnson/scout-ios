import Auth
import Foundation
import ScoutDomain

/// One SDK client owns refresh and Keychain storage. Debug builds can also display the verified account email.
public actor SupabaseSessionAuthenticator: AccountCreating, PasswordRecovering {
    private let realtime: MessageRealtime?
    private let auth: AuthClient
    private let recovery: RecoveryIntentStore
    private let verifyToken: @Sendable (String) async throws -> UUID
    public init(projectURL: URL, publishableKey: String, backendURL: URL) throws {
        realtime = MessageRealtime(url: projectURL, key: publishableKey)
        recovery = RecoveryIntentStore(storage: RecoveryKeychainStorage(),
                                       key: "scout.dev.\(projectURL.host ?? "unknown").recovery")
        let verifier = try BFFSessionVerifier(baseURL: backendURL)
        verifyToken = { try await verifier.verify(accessToken: $0) }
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

    init(auth: AuthClient, recovery: RecoveryIntentStore, verifyToken: @escaping @Sendable (String) async throws -> UUID) {
        realtime = nil
        self.auth = auth; self.recovery = recovery; self.verifyToken = verifyToken
    }

    public nonisolated func onboardingProvider(baseURL: URL) throws -> BFFOnboardingProvider {
        try BFFOnboardingProvider(baseURL: baseURL) { [self] userID in
            try await onboardingToken(userID: userID)
        }
    }

    public nonisolated func profileProvider(baseURL: URL) throws -> BFFProfileProvider {
        try BFFProfileProvider(baseURL: baseURL) { [self] userID in
            try await onboardingToken(userID: userID)
        }
    }

    public nonisolated func swipeProvider(baseURL: URL) throws -> BFFSwipeProvider {
        try BFFSwipeProvider(baseURL: baseURL, realtime: realtime) { [self] userID in
            try await onboardingToken(userID: userID)
        }
    }

    func onboardingToken(userID: UUID) async throws -> String {
        // A recovery-only session must never become an authenticated onboarding session.
        if let intent = try recovery.read(), intent.phase != .cancelled { throw ScreenFailure.unauthorized }
        do {
            let session = try await auth.session
            guard session.user.id == userID, session.user.emailConfirmedAt != nil, !session.user.isAnonymous else { throw ScreenFailure.unauthorized }
            return session.accessToken
        } catch AuthError.sessionMissing { throw ScreenFailure.unauthorized }
    }

    public func signIn(email: String, password: String) async throws -> UUID {
        do {
            if try recovery.read() != nil { try await cancelRecovery() }
            let session = try await auth.signIn(email: email, password: password)
            return try await verify(session)
        } catch { throw safe(error) }
    }

    public func signUp(email: String, password: String) async throws -> SignupOutcome {
        do {
            if try recovery.read() != nil { try await cancelRecovery() }
            let response: AuthResponse
            do {
                response = try await auth.signUp(email: email, password: password, redirectTo: AuthCallback.url)
            } catch let error as AuthError where [.emailExists, .userAlreadyExists].contains(error.errorCode) {
                throw AuthenticationFailure.emailAlreadyRegistered
            }
            try recovery.remove()
            // Providers may obfuscate existing accounts. A user-only response grants no access.
            guard let session = response.session else { return .confirmationPending }
            do {
                return .verified(try await verify(session))
            } catch AuthenticationFailure.confirmationRequired {
                throw AuthenticationFailure.confirmationRequired
            } catch {
                throw AuthenticationFailure.signupVerificationFailed
            }
        } catch {
            let failure = safe(error)
            throw failure == .unavailable ? AuthenticationFailure.signupUnavailable : failure
        }
    }

    public func resendConfirmation(email: String) async throws {
        do { try await auth.resend(email: email, type: .signup, emailRedirectTo: AuthCallback.url); try recovery.remove() }
        catch { throw safe(error) }
    }

    public func restore() async throws -> UUID? {
        do {
            if let intent = try recovery.read(), intent.phase != .cancelled { return nil }
            return try await verify(auth.session)
        }
        catch AuthError.sessionMissing { return nil }
        catch { throw safe(error) }
    }

    public func handleCallback(_ url: URL) async throws -> UUID {
        guard AuthCallback.accepts(url) else { throw AuthenticationFailure.invalidCallback }
        guard try recovery.read() == nil else { throw AuthenticationFailure.expired }
        do { return try await verify(auth.session(from: url)) }
        catch { throw AuthenticationFailure.invalidCallback }
    }

    public func signOut() async throws {
        // Local scope revokes this session and clears the SDK's Keychain state.
        do { try recovery.cancel(); try await auth.signOut(scope: .local) }
        catch { throw safe(error) }
    }

    public func requestPasswordReset(email: String) async throws {
        do {
            try recovery.cancel()
            // A recovery flow never inherits another account's active session.
            try await auth.signOut(scope: .local)
            let intent = RecoveryIntent(phase: .requested, email: email, expiresAt: Date().addingTimeInterval(3600))
            try recovery.write(intent)
            do { try await auth.resetPasswordForEmail(email, redirectTo: AuthCallback.url) }
            catch { try recovery.cancel(); throw error }
        } catch { throw safe(error) }
    }

    public func restoreFlow() async throws -> NativeAuthSession {
        do {
            guard let intent = try recovery.read() else {
                return try await restore().map(NativeAuthSession.verified) ?? .signedOut
            }
            switch intent.phase {
            case .cancelled: return try await restore().map(NativeAuthSession.verified) ?? .signedOut
            case .updated:
                // SDK removes local state before its logout request; no other-device revocation claim.
                try? await auth.signOut(scope: .local)
                return .passwordUpdated
            case .requested:
                return intent.isExpired ? .recoveryExpired : .resetRequested(email: intent.email)
            case .authorized(let id):
                guard !intent.isExpired else { try await cancelRecovery(); return .recoveryExpired }
                let session = try await auth.session
                guard session.user.id == id, intent.matches(email: session.user.email) else {
                    try await cancelRecovery(); return .recoveryExpired
                }
                _ = try await verify(session)
                return .passwordRecovery
            }
        } catch AuthError.sessionMissing { return .recoveryExpired }
        catch { throw safe(error) }
    }

    public func callbackFlow(_ url: URL) async throws -> NativeAuthSession {
        guard AuthCallback.accepts(url) else { throw AuthenticationFailure.invalidCallback }
        guard var intent = try recovery.read() else { return .verified(try await handleCallback(url)) }
        guard intent.phase == .requested, !intent.isExpired else {
            throw AuthenticationFailure.expired
        }
        do {
            // Pinned SDK emits signedIn, not passwordRecovery, for PKCE. The successful
            // exchange is bound to the reset request's SDK-stored verifier and local intent.
            let session = try await auth.session(from: url)
            guard intent.matches(email: session.user.email) else { throw AuthenticationFailure.identityMismatch }
            let id = try await verify(session)
            intent.phase = .authorized(id)
            try recovery.write(intent)
            return .passwordRecovery
        } catch {
            try? await cancelRecovery()
            throw AuthenticationFailure.expired
        }
    }

    public func updatePassword(_ password: String) async throws {
        do {
            guard var intent = try recovery.read(), case .authorized(let id) = intent.phase,
                  !intent.isExpired else { throw AuthenticationFailure.expired }
            let session = try await auth.session
            guard session.user.id == id, intent.matches(email: session.user.email) else { throw AuthenticationFailure.identityMismatch }
            _ = try await verify(session)
            let updated = try await auth.update(user: UserAttributes(password: password))
            guard updated.id == id else { throw AuthenticationFailure.identityMismatch }
            intent.phase = .updated
            do { try recovery.write(intent) }
            catch { try? await auth.signOut(scope: .local); throw error }
            // Clear local session even if remote revocation is unavailable; SDK does this first.
            try? await auth.signOut(scope: .local)
        } catch { throw safe(error) }
    }

    public func cancelRecovery() async throws {
        try recovery.cancel()
        try await auth.signOut(scope: .local)
    }

    private func verify(_ session: Session) async throws -> UUID {
        guard session.user.emailConfirmedAt != nil, !session.user.isAnonymous else {
            throw AuthenticationFailure.confirmationRequired
        }
        let userID = try await verifyToken(session.accessToken)
        guard userID == session.user.id else { throw AuthenticationFailure.identityMismatch }
        return userID
    }

    private func safe(_ error: Error) -> AuthenticationFailure {
        if let known = error as? AuthenticationFailure { return known }
        if case AuthError.sessionMissing = error { return .expired }
        if let authError = error as? AuthError {
            if authError.errorCode == .samePassword { return .samePassword }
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

#if DEBUG
extension SupabaseSessionAuthenticator: DebugAccountProviding {
    public func accountEmail(for userID: UUID) async -> String? {
        guard let user = auth.currentUser, user.id == userID,
              user.emailConfirmedAt != nil, !user.isAnonymous else { return nil }
        return user.email
    }
}
#endif
