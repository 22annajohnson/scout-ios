import Foundation

public enum AuthenticationFailure: Error, Equatable, Sendable {
    case invalidCredentials, confirmationRequired, unavailable, invalidCallback, identityMismatch, expired, weakPassword, rateLimited, signupUnavailable
}

/// Native operations only. Tokens never enter the component tree or generic action payloads.
public protocol SessionAuthenticating: Sendable {
    func signIn(email: String, password: String) async throws -> UUID
    func restore() async throws -> UUID?
    func handleCallback(_ url: URL) async throws -> UUID
    func signOut() async throws
}

/// A signup acknowledgement is not proof that an account exists or email was delivered.
public enum SignupOutcome: Equatable, Sendable {
    case confirmationPending
    case verified(UUID)
}

public protocol AccountCreating: SessionAuthenticating {
    func signUp(email: String, password: String) async throws -> SignupOutcome
    func resendConfirmation(email: String) async throws
}

public enum AuthCallback {
    public static let url = URL(string: "scout://auth/callback")!
    public static func accepts(_ url: URL) -> Bool {
        guard url.scheme == "scout", url.host == "auth", url.path == "/callback",
              url.user == nil, url.password == nil, url.port == nil, url.fragment == nil,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              items.count == 1, items.first?.name == "code",
              let code = items.first?.value, !code.isEmpty, code.count <= 2_048 else { return false }
        return true
    }
}
