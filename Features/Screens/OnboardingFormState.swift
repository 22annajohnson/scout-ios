import Foundation
import Observation

/// Profile draft values are separate from secure authentication inputs and scoped to one account.
@MainActor @Observable public final class OnboardingFormState {
    public var firstName = ""
    public var age = ""
    public var sportID: String?
    public var photoData: Data?
    public init() {}
    public func clear() { firstName = ""; age = ""; sportID = nil; photoData = nil }
}
