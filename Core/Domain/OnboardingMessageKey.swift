/// Native outcomes select semantic keys; server copy cannot authorize state or actions.
public enum OnboardingMessageKey: String, CaseIterable, Sendable {
    case loading, unavailableTitle, unavailableDetail, retry, signOut, alertTitle, dismiss, retryPhoto, pendingPhoto, saving, uploading, preparingPhoto, locating, basicsInvalid, locationDenied, photoInvalid, deviceFailed, uploadPending, requestFailed

    /// Initial/offline and legacy-contract fallback only; never cached across accounts.
    public var offlineFallback: String {
        switch self {
        case .loading: return "Getting your setup ready"
        case .unavailableTitle: return "Your setup is unavailable"
        case .unavailableDetail: return "Your progress will appear here once it is loaded."
        case .retry: return "Try again"
        case .signOut: return "Sign out"
        case .alertTitle: return "Scout"
        case .dismiss: return "OK"
        case .retryPhoto: return "Retry photo"
        case .pendingPhoto: return "Photo not saved"
        case .saving: return "Saving your progress"
        case .uploading: return "Uploading your photo"
        case .preparingPhoto: return "Preparing your photo"
        case .locating: return "Finding your approximate area"
        case .basicsInvalid: return "Enter your first name and an age of 18 or older."
        case .locationDenied: return "Location access is off. You can allow it in Settings or skip this step."
        case .photoInvalid: return "Choose a photo that can be opened and is smaller than 20 MB."
        case .deviceFailed: return "That didn’t work. Please try again, or skip this optional step."
        case .uploadPending: return "Finish uploading your photo before continuing."
        case .requestFailed: return "Your setup couldn’t be loaded or saved. Please try again."
        }
    }
}
