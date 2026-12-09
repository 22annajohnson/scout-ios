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
    }
    private var state: State = .signedOut
    public var verifiedUserID: UUID? {
        if case .verified(let id) = state { return id }
        return nil
    }
    public var isBusy: Bool {
        switch state {
        case .authenticating, .resending, .signingOut: true
        case .signedOut, .confirmationPending, .verified: false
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
    public private(set) var message: String?
    private let service: any SessionAuthenticating
    private var generation = UUID()
    private var queuedCallback: URL?
    public init(service: any SessionAuthenticating) { self.service = service }

    public func signIn(form: NativeFormState) async {
        guard !isBusy else { return }
        let email = form.email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@"), !form.password.isEmpty else {
            message = "Enter your email address and password."; return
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
        guard legalConfigured else { message = "Account creation is waiting for Scout’s legal information."; return }
        let email = form.email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@"), !form.password.isEmpty else {
            message = "Enter your email address and password."; return
        }
        guard form.password == form.passwordConfirmation else {
            message = "Your passwords don’t match."; return
        }
        guard let creator = service as? any AccountCreating else {
            message = "Account creation is not available yet."; return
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
            message = "If confirmation is available, check your inbox for a new link."
        } catch {
            message = "We couldn’t request another email. Wait a moment and try again."
        }
    }

    public func leaveConfirmation() {
        guard case .confirmationPending = state else { return }
        state = .signedOut
    }

    public func restore() async { await perform { try await self.service.restore() } }
    public func callback(_ url: URL) async {
        if case .signingOut = state { return }
        guard AuthCallback.accepts(url) else { message = "This link is invalid or expired. Please request another link."; return }
        if isBusy { queuedCallback = url; return }
        await perform { try await self.service.handleCallback(url) }
    }
    public func signOut() async {
        guard !isBusy else { return }
        generation = UUID(); queuedCallback = nil; message = nil; state = .signingOut
        defer { queuedCallback = nil; state = .signedOut; finishOperation() }
        do { try await service.signOut() }
        catch { message = "Sign-out could not finish. Please try again before closing Scout." }
    }
    public func dismissMessage() { message = nil }
    public func unavailableDestination() { message = "This account flow is not available yet." }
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
            case .invalidCredentials: message = "We couldn’t sign you in. Check your email and password."
            case .confirmationRequired: message = "Confirm your email before signing in."
            case .invalidCallback: message = "This link is invalid or expired. Please sign in again."
            case .weakPassword: message = "Choose a stronger, unique password and try again."
            case .rateLimited: message = "Too many requests. Please wait before trying again."
            case .signupUnavailable: message = "Account creation is unavailable. Please try again later."
            case .expired: message = "Your session could not be verified. Please sign in again."
            default: message = "We couldn’t verify your session. Check your connection and try again."
            }
        }
    }
}
