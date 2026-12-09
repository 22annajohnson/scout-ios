/// Native events select a key; server presentation copy never determines authentication state.
public enum AuthMessageKey: String, CaseIterable, Sendable {
    case missingCredentials, legalUnavailable, passwordMismatch, signupUnavailable
    case confirmationRequired, confirmationResent, resendFailed, invalidCallback, signOutFailed
    case unavailableFlow, invalidCredentials, weakPassword, rateLimited, sessionExpired, verificationFailed

    case missingEmail, missingPassword, resetRequestFailed, passwordUpdateFailed, recoveryExpired

    public static var authFlowKeys: [Self] { allCases.filter { ![.missingEmail, .missingPassword, .resetRequestFailed, .passwordUpdateFailed, .recoveryExpired].contains($0) } }

    /// Used only when no validated server catalog is available (including older capabilities).
    public var offlineFallback: String {
        switch self {
        case .confirmationResent: "If confirmation is available, check your inbox."
        case .confirmationRequired: "Confirm your email before signing in."
        default: "Scout couldn’t complete this request. Please try again."
        }
    }
}
