import Observation
import ScoutDomain

/// Intentionally not Codable. Never passed to the presentation provider or telemetry.
@MainActor @Observable
public final class NativeFormState {
    public var email = ""
    public var password = ""
    public var passwordConfirmation = ""
    public init() {}
    public func clear() { email = ""; clearPasswords() }
    public func clearPasswords() { password = ""; passwordConfirmation = "" }
    public subscript(field: AuthField) -> String {
        get {
            switch field {
            case .email: email
            case .password: password
            case .passwordConfirmation: passwordConfirmation
            }
        }
        set {
            switch field {
            case .email: email = newValue
            case .password: password = newValue
            case .passwordConfirmation: passwordConfirmation = newValue
            }
        }
    }
}
