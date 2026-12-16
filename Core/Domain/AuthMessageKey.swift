/// Native events select a key; server presentation copy never determines authentication state.
public enum AuthMessageKey: String, CaseIterable, Sendable {
    case missingCredentials, legalUnavailable, passwordMismatch, signupUnavailable
    case confirmationRequired, confirmationResent, resendFailed, invalidCallback, signOutFailed
    case unavailableFlow, invalidCredentials, weakPassword, rateLimited, sessionExpired, verificationFailed

    case missingEmail, missingPassword, resetRequestFailed, passwordUpdateFailed, recoveryExpired

    // Native signup outcomes are outside the closed server catalogs.
    case emailAlreadyRegistered, signupVerificationFailed

    static var recoveryKeys: [Self] { allCases.filter { ![.emailAlreadyRegistered, .signupVerificationFailed].contains($0) } }
    public static var authFlowKeys: [Self] { recoveryKeys.filter { ![.missingEmail, .missingPassword, .resetRequestFailed, .passwordUpdateFailed, .recoveryExpired].contains($0) } }

    /// Used only when no validated server catalog is available (including older capabilities).
    public var offlineFallback: String {
        switch self {
        case .emailAlreadyRegistered: "This email is already registered. Sign in or reset your password."
        case .signupVerificationFailed: "Your account was created, but Scout couldn’t verify your session. Please sign in to continue."
        case .confirmationResent: "If confirmation is available, check your inbox."
        case .confirmationRequired: "Confirm your email before signing in."
        default: "Scout couldn’t complete this request. Please try again."
        }
    }
}
