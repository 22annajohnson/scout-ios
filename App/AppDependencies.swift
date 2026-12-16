import Foundation
import ScoutData
import ScoutDomain
import ScoutFeatures

/// The composition root is the only place that selects concrete data providers.
struct AppDependencies {
    let appInfoProvider: any AppInfoProviding

    static func live() -> AppDependencies {
        AppDependencies(appInfoProvider: BundleAppInfoProvider())
    }

    func makeLaunchModel() -> LaunchModel {
        LaunchModel(appInfoProvider: appInfoProvider)
    }
}


extension AppDependencies {
    @MainActor func makeScreenHost() -> ScreenHost {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--signout-signup-fixture") {
            return ScreenHost(model: ScreenHostModel(provider: FixtureScreenProvider()),
                              authentication: AuthenticationModel(service: OnboardingPreviewAuthentication()))
        }
        if ProcessInfo.processInfo.arguments.contains("--onboarding-fixture") {
            return ScreenHost(model: ScreenHostModel(provider: FixtureScreenProvider()),
                              authentication: AuthenticationModel(service: OnboardingPreviewAuthentication()),
                              onboardingProvider: OnboardingPreviewProvider(), location: OnboardingLocationService(), photos: OnboardingPhotoProcessor())
        }
        if ProcessInfo.processInfo.arguments.contains("--recovery-fixture") {
            return ScreenHost(model: ScreenHostModel(provider: FixtureScreenProvider(resourceName: "recovery-new-password", capability: .recovery)),
                              authentication: AuthenticationModel(service: RecoveryPreviewAuthentication()))
        }
        if ProcessInfo.processInfo.arguments.contains("--signup-fixture") || ProcessInfo.processInfo.arguments.contains("--signup-mock-fixture") {
            let mock = ProcessInfo.processInfo.arguments.contains("--signup-mock-fixture")
            return ScreenHost(model: ScreenHostModel(provider: FixtureScreenProvider(resourceName: mock ? "auth-messages-create-account" : "auth-flow-create-account", capability: mock ? .authMessages : .authFlow)),
                              authentication: AuthenticationModel(service: UnconfiguredAuthentication()), legal: mock ? .development : .unapproved)
        }
        if ProcessInfo.processInfo.arguments.contains("--presentation-fixture") {
            return ScreenHost(model: ScreenHostModel(provider: FixtureScreenProvider(resourceName: "presentation-alternate", capability: .styledComposition)),
                              authentication: AuthenticationModel(service: UnconfiguredAuthentication()))
        }
        if ProcessInfo.processInfo.arguments.contains("--composition-fixture") {
            return ScreenHost(model: ScreenHostModel(provider: FixtureScreenProvider(resourceName: "composition-alternate-layout", capability: .composition)),
                              authentication: AuthenticationModel(service: UnconfiguredAuthentication()))
        }
        if ProcessInfo.processInfo.arguments.contains("--contract-fixture") || ProcessInfo.processInfo.environment["SCOUT_UNIT_TEST_HOST"] == "1" {
            return ScreenHost(model: ScreenHostModel(provider: FixtureScreenProvider()),
                              authentication: AuthenticationModel(service: UnconfiguredAuthentication()))
        }
        #endif
        let backendURL: URL
        #if DEBUG
        let bundledURL = Bundle.main.object(forInfoDictionaryKey: "ScoutBackendURL") as? String
        let configuredURL = bundledURL.flatMap { URL(string: $0) }.flatMap { $0.scheme == "https" || $0.scheme == "http" ? $0.absoluteString : nil }
        backendURL = URL(string: ProcessInfo.processInfo.environment["SCOUT_BFF_URL"] ?? configuredURL ?? "https://scout-backend-7trc.onrender.com")!
        #else
        // A reviewed HTTPS service URL must be configured before release integration.
        backendURL = URL(string: "https://unconfigured.invalid")!
        #endif
        do {
            let screenProvider = try BFFScreenProvider(baseURL: backendURL, capability: .recovery)
            let service = try SupabaseSessionAuthenticator(
                projectURL: URL(string: "https://lrcpifrphqymisfdltue.supabase.co")!,
                publishableKey: "sb_publishable_JvxJ6b5ZUWTqmr5Bo3Zaqw_uJNC7jd7",
                backendURL: backendURL)
            return ScreenHost(model: ScreenHostModel(provider: screenProvider),
                              authentication: AuthenticationModel(service: service), legal: .development,
                              onboardingProvider: try service.onboardingProvider(baseURL: backendURL),
                              swipeProvider: try service.swipeProvider(baseURL: backendURL),
                              profileProvider: try service.profileProvider(baseURL: backendURL),
                              profileStore: try FileProfileDraftStore(baseURL: backendURL),
                              location: OnboardingLocationService(), photos: OnboardingPhotoProcessor())
        } catch {
            return ScreenHost(model: ScreenHostModel(provider: UnconfiguredScreenProvider()),
                              authentication: AuthenticationModel(service: UnconfiguredAuthentication()))
        }
    }
}

#if DEBUG
private struct FixtureScreenProvider: ScreenProviding {
    var resourceName = "auth-login"
    var capability: ScreenCapability = .legacyAuth
    func screen(_ route: AuthScreenRoute) async throws -> ScreenDocument {
        if route == .createAccount {
            return try await FixtureScreenProvider(resourceName: "auth-flow-create-account", capability: .authFlow).loginScreen()
        }
        guard route == .login || (capability == .recovery && route == .newPassword) else { throw ScreenFailure.unsupported }
        return try await loginScreen()
    }
    func loginScreen() async throws -> ScreenDocument {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "json") else {
            throw ScreenFailure.configuration
        }
        return try ScreenDocument.decode(Data(contentsOf: url), capability: capability)
    }
}
#endif

private struct UnconfiguredScreenProvider: ScreenProviding {
    func loginScreen() async throws -> ScreenDocument { throw ScreenFailure.configuration }
}
private struct UnconfiguredAuthentication: SessionAuthenticating {
    func signIn(email: String, password: String) async throws -> UUID { throw AuthenticationFailure.unavailable }
    func restore() async throws -> UUID? { nil }
    func handleCallback(_ url: URL) async throws -> UUID { throw AuthenticationFailure.invalidCallback }
    func signOut() async throws {}
}

#if DEBUG
/// Offline rendering only; this service never exchanges credentials or changes a password.
private struct RecoveryPreviewAuthentication: PasswordRecovering {
    func restoreFlow() async throws -> NativeAuthSession { .passwordRecovery }
    func callbackFlow(_ url: URL) async throws -> NativeAuthSession { throw AuthenticationFailure.invalidCallback }
    func requestPasswordReset(email: String) async throws { throw AuthenticationFailure.unavailable }
    func updatePassword(_ password: String) async throws { throw AuthenticationFailure.unavailable }
    func cancelRecovery() async throws {}
    func signIn(email: String, password: String) async throws -> UUID { throw AuthenticationFailure.unavailable }
    func restore() async throws -> UUID? { nil }
    func handleCallback(_ url: URL) async throws -> UUID { throw AuthenticationFailure.invalidCallback }
    func signOut() async throws {}
}
#endif

#if DEBUG
/// Offline component preview only; this provider cannot persist any onboarding values.
private struct OnboardingPreviewProvider: OnboardingProviding {
    func load(userID: UUID) async throws -> OnboardingSnapshot {
        if ProcessInfo.processInfo.arguments.contains("--slow-onboarding-fixture") { try await Task.sleep(for: .seconds(5)) }
        let name = ProcessInfo.processInfo.environment["SCOUT_ONBOARDING_FIXTURE"] ?? "onboarding-basics"
        guard ["onboarding-basics", "onboarding-sport-choice", "onboarding-saved-photo", "onboarding-v2-basics"].contains(name),
              let url = Bundle.main.url(forResource: name, withExtension: "json") else { throw ScreenFailure.configuration }
        return try .decode(Data(contentsOf: url), expectedUserID: userID, capability: name == "onboarding-v2-basics" ? .onboardingPresentation : .onboarding)
    }
    func submit(_ mutation: OnboardingMutation, userID: UUID) async throws -> OnboardingSnapshot {
        if ProcessInfo.processInfo.arguments.contains("--slow-onboarding-fixture") { try await Task.sleep(for: .seconds(5)) }
        throw ScreenFailure.unavailable
    }
    func upload(_ jpeg: Data, revision: Int, idempotencyKey: UUID, userID: UUID) async throws -> OnboardingPhotoReceipt { throw ScreenFailure.unavailable }
    func photo(_ photoID: UUID, userID: UUID) async throws -> Data { throw ScreenFailure.unavailable }
}
private struct OnboardingPreviewAuthentication: SessionAuthenticating {
    func restore() async throws -> UUID? { UUID(uuidString: "11111111-1111-4111-8111-111111111111") }
    func signIn(email: String, password: String) async throws -> UUID { throw AuthenticationFailure.unavailable }
    func handleCallback(_ url: URL) async throws -> UUID { throw AuthenticationFailure.invalidCallback }
    func signOut() async throws {}
}
#endif
