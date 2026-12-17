import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
public final class AuthenticationModel {
    private enum State {
        case signedOut
        case confirmationPending(email: String)
        case verified(UUID)
        case authenticating(pendingEmail: String?)
        case resending(email: String)
        case signingOut
        case resetRequested(email: String), passwordRecovery, passwordUpdated, recoveryExpired
        case sendingReset, resendingReset(email: String), updatingPassword
    }
    private var state: State = .signedOut
    public var verifiedUserID: UUID? {
        if case .verified(let id) = state { return id }
        return nil
    }
    public var isBusy: Bool {
        switch state {
        case .authenticating, .resending, .signingOut, .sendingReset, .resendingReset, .updatingPassword: true
        default: false
        }
    }
    public var recoveryState: RecoveryState {
        switch state {
        case .resetRequested, .resendingReset: .resetRequested
        case .passwordRecovery, .updatingPassword: .passwordRecovery
        case .passwordUpdated: .passwordUpdated
        case .recoveryExpired: .recoveryExpired
        default: .none
        }
    }
    private var pendingEmail: String? {
        switch state {
        case .confirmationPending(let email), .resending(let email): email
        case .authenticating(let email): email
        default: nil
        }
    }
    public var confirmationPending: Bool { pendingEmail != nil }
    public private(set) var message: AuthMessageKey?
    #if DEBUG
    func accountEmail(for userID: UUID) async -> String? {
        guard verifiedUserID == userID, let source = service as? any DebugAccountProviding else { return nil }
        let email = await source.accountEmail(for: userID)
        return verifiedUserID == userID ? email : nil
    }
    #endif

    private let service: any SessionAuthenticating
    private var generation = UUID()
    private var queuedCallback: URL?
    public init(service: any SessionAuthenticating) { self.service = service }

    public func signIn(form: NativeFormState) async {
        guard !isBusy else { return }
        let email = form.email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@"), !form.password.isEmpty else {
            message = .missingCredentials; return
        }
        state = .signedOut
        await perform {
            do { return try await self.service.signIn(email: email, password: form.password) }
            catch AuthenticationFailure.confirmationRequired { self.state = .authenticating(pendingEmail: email); throw AuthenticationFailure.confirmationRequired }
        }
        form.clearPasswords()
    }
    public func signUp(form: NativeFormState, legalConfigured: Bool) async {
        guard !isBusy else { return }
        guard legalConfigured else { message = .legalUnavailable; return }
        let email = form.email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@"), !form.password.isEmpty else {
            message = .missingCredentials; return
        }
        guard form.password == form.passwordConfirmation else {
            message = .passwordMismatch; return
        }
        guard let creator = service as? any AccountCreating else {
            message = .signupUnavailable; return
        }
        let password = form.password
        form.clearPasswords()
        state = .signedOut
        await perform {
            let outcome = try await creator.signUp(email: email, password: password)
            try Task.checkCancellation()
            switch outcome {
            case .confirmationPending: self.state = .authenticating(pendingEmail: email); return nil
            case .verified(let id): return id
            }
        }
    }

    public func resendConfirmation() async {
        guard !isBusy, let email = pendingEmail, let creator = service as? any AccountCreating else { return }
        state = .resending(email: email); message = nil
        defer { finishOperation() }
        do {
            try await creator.resendConfirmation(email: email)
            message = .confirmationResent
        } catch {
            message = .resendFailed
        }
    }

    public func leaveConfirmation() {
        guard case .confirmationPending = state else { return }
        state = .signedOut
    }

    public func restore() async {
        if let recovery = service as? any PasswordRecovering {
            await performFlow { try await recovery.restoreFlow() }
        } else { await perform { try await self.service.restore() } }
    }
    public func callback(_ url: URL) async {
        if case .signingOut = state { return }
        guard AuthCallback.accepts(url) else { message = .invalidCallback; return }
        if isBusy { queuedCallback = url; return }
        if let recovery = service as? any PasswordRecovering {
            await performFlow { try await recovery.callbackFlow(url) }
        } else { await perform { try await self.service.handleCallback(url) } }
    }
    public func signOut() async {
        guard !isBusy else { return }
        generation = UUID(); queuedCallback = nil; message = nil; state = .signingOut
        defer { queuedCallback = nil; state = .signedOut; finishOperation() }
        do { try await service.signOut() }
        catch { message = .signOutFailed }
    }
    public func sendPasswordReset(form: NativeFormState) async {
        guard !isBusy, verifiedUserID == nil, let recovery = service as? any PasswordRecovering else { return }
        let email: String
        if case .resetRequested(let pending) = state { email = pending }
        else { email = form.email.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard email.contains("@") else { message = .missingEmail; return }
        form.clearPasswords()
        let resending = recoveryState == .resetRequested
        state = resending ? .resendingReset(email: email) : .sendingReset; message = nil
        defer { finishOperation() }
        do {
            try await recovery.requestPasswordReset(email: email)
            state = .resetRequested(email: email)
        } catch {
            state = resending ? .recoveryExpired : .signedOut
            message = (error as? AuthenticationFailure) == .rateLimited ? .rateLimited : .resetRequestFailed
        }
    }

    public func updatePassword(form: NativeFormState) async {
        guard case .passwordRecovery = state, let recovery = service as? any PasswordRecovering else { return }
        guard !form.password.isEmpty else { message = .missingPassword; return }
        guard form.password == form.passwordConfirmation else { message = .passwordMismatch; return }
        let password = form.password; form.clearPasswords()
        state = .updatingPassword; message = nil
        defer { finishOperation() }
        do { try await recovery.updatePassword(password); state = .passwordUpdated }
        catch {
            if (error as? AuthenticationFailure) == .expired || (error as? AuthenticationFailure) == .identityMismatch {
                state = .recoveryExpired; message = .recoveryExpired
            } else {
                state = .passwordRecovery
                message = [.weakPassword, .samePassword].contains(error as? AuthenticationFailure) ? .weakPassword : .passwordUpdateFailed
            }
        }
    }

    public func leaveRecovery() async {
        guard !isBusy else { return }
        guard recoveryState != .none, let recovery = service as? any PasswordRecovering else { return }
        generation = UUID(); queuedCallback = nil; state = .signingOut
        defer { queuedCallback = nil; state = .signedOut }
        do { try await recovery.cancelRecovery() }
        catch { message = .signOutFailed }
    }

    private func performFlow(_ operation: () async throws -> NativeAuthSession) async {
        guard !isBusy else { return }
        let request = UUID(); generation = request
        state = .authenticating(pendingEmail: pendingEmail); message = nil
        defer { if generation == request { finishOperation() } }
        do {
            let outcome = try await operation()
            guard generation == request, !Task.isCancelled else { return }
            switch outcome {
            case .signedOut: state = .signedOut
            case .verified(let id): state = .verified(id)
            case .resetRequested(let email): state = .resetRequested(email: email)
            case .passwordRecovery: state = .passwordRecovery
            case .passwordUpdated: state = .passwordUpdated
            case .recoveryExpired: state = .recoveryExpired
            }
        } catch {
            guard generation == request, !Task.isCancelled else { return }
            switch error as? AuthenticationFailure {
            case .expired: state = .recoveryExpired; message = .recoveryExpired
            case .invalidCallback: message = .invalidCallback
            case .confirmationRequired: message = .confirmationRequired
            default: message = .verificationFailed
            }
        }
    }

    public func dismissMessage() { message = nil }
    public func unavailableDestination() { message = .unavailableFlow }
    private func finishOperation() {
        switch state {
        case .authenticating(let email):
            state = email.map { .confirmationPending(email: $0) } ?? .signedOut
        case .resending(let email): state = .confirmationPending(email: email)
        default: break
        }
        if let callback = queuedCallback {
            queuedCallback = nil
            let request = generation
            Task {
                guard self.generation == request else { return }
                await self.callback(callback)
            }
        }
    }
    private func perform(_ operation: () async throws -> UUID?) async {
        guard !isBusy else { return }
        let request = UUID(); generation = request
        state = .authenticating(pendingEmail: pendingEmail); message = nil
        defer { if generation == request { finishOperation() } }
        do {
            let id = try await operation()
            guard generation == request, !Task.isCancelled else { return }
            if let id { state = .verified(id) }
        } catch {
            guard generation == request, !Task.isCancelled else { return }
            switch error as? AuthenticationFailure {
            case .invalidCredentials: message = .invalidCredentials
            case .confirmationRequired: message = .confirmationRequired
            case .invalidCallback: message = .invalidCallback
            case .weakPassword: message = .weakPassword
            case .rateLimited: message = .rateLimited
            case .signupUnavailable: message = .signupUnavailable
            case .emailAlreadyRegistered: message = .emailAlreadyRegistered
            case .signupVerificationFailed: message = .signupVerificationFailed
            case .expired: message = .sessionExpired
            default: message = .verificationFailed
            }
        }
    }
}
