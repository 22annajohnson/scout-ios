import ScoutDesignSystem
import ScoutDomain
import SwiftUI

public struct ScreenHost: View {
    @State private var model: ScreenHostModel
    @State private var form = NativeFormState()
    @State private var authentication: AuthenticationModel
    private let onboardingProvider: (any OnboardingProviding)?
    private let profileProvider: (any ProfileProviding)?
    private let profileStore: (any ProfileDraftStoring)?
    private let swipeProvider: (any SwipeProviding)?
    private let location: (any OnboardingLocationProviding)?
    private let photos: (any OnboardingPhotoPreparing)?
    private let legal: LegalConfiguration?
    @Environment(\.scenePhase) private var scenePhase
    public init(model: ScreenHostModel, authentication: AuthenticationModel, legal: LegalConfiguration? = nil,
                onboardingProvider: (any OnboardingProviding)? = nil,
                swipeProvider: (any SwipeProviding)? = nil,
                profileProvider: (any ProfileProviding)? = nil, profileStore: (any ProfileDraftStoring)? = nil,
                location: (any OnboardingLocationProviding)? = nil, photos: (any OnboardingPhotoPreparing)? = nil) {
        self.onboardingProvider = onboardingProvider; self.location = location; self.photos = photos
        self.swipeProvider = swipeProvider; self.profileProvider = profileProvider; self.profileStore = profileStore
        self.legal = legal
        self._model = State(initialValue: model)
        self._authentication = State(initialValue: authentication)
    }
    private var authMessages: [AuthMessageKey: String] {
        if case .loaded(let document) = model.state { return document.authMessages }
        return [:]
    }
    private var rendersVerifiedComposition: Bool {
        if case let .loaded(document) = model.state { return document.requiresVerifiedSession }
        return false
    }
    public var body: some View {
        Group {
            if let userID = authentication.verifiedUserID, !rendersVerifiedComposition {
                if let onboardingProvider, let location, let photos {
                    OnboardingHost(userID: userID, model: OnboardingModel(provider: onboardingProvider), location: location, photos: photos, swipeProvider: swipeProvider, profileProvider: profileProvider, profileStore: profileStore) {
                        form.clear(); await authentication.signOut(); await model.load(.login)
                    }.id(userID)
                } else {
                ContentUnavailableView {
                    Label("Session verified", systemImage: "checkmark.shield")
                } description: {
                    Text("Spring Boot verified your Scout account.\nUser ID: \(userID.uuidString.lowercased())")
                        .accessibilityIdentifier("session.verifiedUserID")
                } actions: {
                    Button("Sign out") { form.clear(); Task { await authentication.signOut(); await model.load(.login) } }
                }
                .background(ScoutAtmosphere())
                }
            } else {
            switch model.state {
            case .idle, .loading:
                ScoutLoadingScreen()
            case .loaded(let document) where !document.permitsRendering(sessionVerified: authentication.verifiedUserID != nil, confirmationPending: authentication.confirmationPending, recoveryState: authentication.recoveryState):
                ContentUnavailableView("Sign in required", systemImage: "lock", description: Text("Verify your session before viewing this screen."))
            case .loaded(let document):
                NativeComponentFactory(node: document.root, form: form, legal: legal) { action in
                    switch action {
                    case .submit, .device: authentication.unavailableDestination()
                    case .native(.signOut): form.clear(); Task { await authentication.signOut(); await model.load(.login) }
                    case .native(.signIn): Task { await authentication.signIn(form: form) }
                    case .native(.signUp): Task { await authentication.signUp(form: form, legalConfigured: legal?.allowsAccountCreation == true) }
                    case .native(.resendConfirmation): Task { await authentication.resendConfirmation() }
                    case .native(.sendPasswordReset): Task { await authentication.sendPasswordReset(form: form) }
                    case .native(.updatePassword): Task { await authentication.updatePassword(form: form) }
                    case .navigate(.login): form.clear(); authentication.leaveConfirmation(); Task { await authentication.leaveRecovery(); await model.load(.login) }
                    case .navigate(.createAccount): form.clear(); authentication.leaveConfirmation(); Task { await authentication.leaveRecovery(); await model.load(.createAccount) }
                    case .navigate(.forgotPassword): form.clearPasswords(); Task { await authentication.leaveRecovery(); await model.load(.forgotPassword) }
                    }
                }
                .disabled(authentication.isBusy)
                .overlay { if authentication.isBusy { ScoutLoadingIndicator("Connecting securely").padding().background(ScoutTheme.canvas, in: Capsule()) } }
            case .failed(let error):
                ContentUnavailableView {
                    Label(error == .unsupported ? "Update required" : "Unable to load Scout", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error == .configuration ? "Scout’s service connection has not been configured." : "Please try again. Your information has not been submitted.")
                } actions: {
                    Button("Try again") { Task { await model.load() } }
                }
                .background(ScoutAtmosphere())
            }
        }
        }
        #if DEBUG
        .environment(authentication)
        #endif
        .preferredColorScheme(.dark)
        .task { await model.load(); await authentication.restore() }
        .onChange(of: authentication.confirmationPending) { _, pending in
            if pending { Task { await model.load(.verifyEmail) } }
        }
        .onChange(of: authentication.recoveryState) { _, state in
            let route: AuthScreenRoute?
            switch state {
            case .none: route = nil
            case .resetRequested: route = .resetRequested
            case .passwordRecovery: route = .newPassword
            case .passwordUpdated: route = .passwordUpdated
            case .recoveryExpired: route = .recoveryExpired
            }
            if let route { Task { await model.load(route) } }
        }
        .onOpenURL { url in form.clear(); Task { await authentication.callback(url) } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { form.clearPasswords() }
            if phase == .active && (authentication.verifiedUserID != nil || authentication.recoveryState != .none) { Task { await authentication.restore() } }
        }
        .onDisappear { model.reset(); form.clear() }
        .alert("Scout", isPresented: Binding(get: { authentication.message != nil }, set: { if !$0 { authentication.dismissMessage() } })) {
            Button("OK") { authentication.dismissMessage() }
        } message: { Text(authentication.message.map { authMessages[$0] ?? $0.offlineFallback } ?? "") }
    }
}
