import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
public final class AuthenticationModel {
    public private(set) var verifiedUserID: UUID?
    public private(set) var isBusy = false
    public private(set) var message: String?
    private let service: any SessionAuthenticating
    private var generation = UUID()
    public init(service: any SessionAuthenticating) { self.service = service }

    public func signIn(form: NativeFormState) async {
        guard !isBusy else { return }
        let email = form.email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@"), !form.password.isEmpty else {
            message = "Enter your email address and password."; return
        }
        await perform { try await self.service.signIn(email: email, password: form.password) }
        form.clearPasswords()
    }
    public func restore() async { await perform { try await self.service.restore() } }
    public func callback(_ url: URL) async { await perform { try await self.service.handleCallback(url) } }
    public func signOut() async {
        guard !isBusy else { return }
        generation = UUID(); verifiedUserID = nil; message = nil; isBusy = true
        do { try await service.signOut() }
        catch { message = "Sign-out could not finish. Please try again before closing Scout." }
        isBusy = false
    }
    public func dismissMessage() { message = nil }
    public func unavailableDestination() { message = "This account flow is not available yet." }
    private func perform(_ operation: () async throws -> UUID?) async {
        guard !isBusy else { return }
        let request = UUID(); generation = request
        isBusy = true; message = nil; verifiedUserID = nil
        defer { if generation == request { isBusy = false } }
        do {
            let id = try await operation()
            guard generation == request, !Task.isCancelled else { return }
            verifiedUserID = id
        } catch {
            guard generation == request, !Task.isCancelled else { return }
            switch error as? AuthenticationFailure {
            case .invalidCredentials: message = "We couldn’t sign you in. Check your email and password."
            case .confirmationRequired: message = "Confirm your email before signing in."
            case .invalidCallback: message = "This link is invalid or expired. Please sign in again."
            case .expired: message = "Your session could not be verified. Please sign in again."
            default: message = "We couldn’t verify your session. Check your connection and try again."
            }
        }
    }
}
