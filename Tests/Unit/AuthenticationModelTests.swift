import Foundation
import ScoutDomain
@testable import ScoutFeatures
import XCTest

#if DEBUG
extension StubAuthentication: DebugAccountProviding {
    func accountEmail(for userID: UUID) async -> String? { "session@example.com" }
}
#endif

final class AuthenticationModelTests: XCTestCase {
    #if DEBUG
    @MainActor func testDevEmailOnlyForCurrentVerifiedAccount() async {
        let id = UUID()
        let model = AuthenticationModel(service: StubAuthentication(identity: id))
        await model.restore()
        let current = await model.accountEmail(for: id)
        let different = await model.accountEmail(for: UUID())
        XCTAssertEqual(current, "session@example.com")
        XCTAssertNil(different)
        await model.signOut()
        let signedOut = await model.accountEmail(for: id)
        XCTAssertNil(signedOut)
    }
    #endif

    @MainActor func testOnlyVerifiedServiceIdentityRoutesToSignedIn() async {
        let identity = UUID()
        let model = AuthenticationModel(service: StubAuthentication(identity: identity))
        let form = NativeFormState(); form.email = "player@example.com"; form.password = "test-password"
        await model.signIn(form: form)
        XCTAssertEqual(model.verifiedUserID, identity)
        XCTAssertEqual(form.password, "")
        await model.signOut()
        XCTAssertNil(model.verifiedUserID)
    }
    @MainActor func testBackendFailureNeverGrantsSession() async {
        let model = AuthenticationModel(service: StubAuthentication(identity: nil))
        let form = NativeFormState(); form.email = "player@example.com"; form.password = "test-password"
        await model.signIn(form: form)
        XCTAssertNil(model.verifiedUserID)
        XCTAssertEqual(model.message, .verificationFailed)
        XCTAssertFalse(model.isBusy)
        XCTAssertEqual(form.password, "")
    }
    @MainActor func testSignupPendingDoesNotGrantSessionAndClearsPasswords() async {
        let service = SignupStub()
        let model = AuthenticationModel(service: service)
        let form = NativeFormState()
        form.email = "player@example.com"; form.password = "test-password"; form.passwordConfirmation = form.password
        await model.signUp(form: form, legalConfigured: true)
        XCTAssertTrue(model.confirmationPending)
        XCTAssertNil(model.verifiedUserID)
        XCTAssertEqual(form.password, "")
        XCTAssertEqual(form.passwordConfirmation, "")
        await model.resendConfirmation()
        XCTAssertEqual(model.message, .confirmationResent)
        let resends = await service.resends
        XCTAssertEqual(resends, 1)
        XCTAssertNil(model.verifiedUserID)
        model.leaveConfirmation()
        await model.resendConfirmation()
        let afterLeaving = await service.resends
        XCTAssertEqual(afterLeaving, 1)
    }

    @MainActor func testSignupRequiresLegalConfigurationAndMatchingPasswords() async {
        let service = SignupStub()
        let model = AuthenticationModel(service: service)
        let form = NativeFormState()
        form.email = "player@example.com"; form.password = "test-password"; form.passwordConfirmation = form.password
        await model.signUp(form: form, legalConfigured: false)
        XCTAssertEqual(model.message, .legalUnavailable)
        form.passwordConfirmation = "different"
        await model.signUp(form: form, legalConfigured: true)
        XCTAssertEqual(model.message, .passwordMismatch)
        let attempts = await service.signups
        XCTAssertEqual(attempts, 0)
        XCTAssertFalse(model.confirmationPending)
        XCTAssertNil(model.verifiedUserID)
    }

    @MainActor func testFailedCallbackRetainsPendingConfirmationWithoutIdentity() async {
        let model = AuthenticationModel(service: SignupStub())
        let form = NativeFormState()
        form.email = "player@example.com"; form.password = "test-password"; form.passwordConfirmation = form.password
        await model.signUp(form: form, legalConfigured: true)
        await model.callback(URL(string: "scout://auth/callback?code=expired-test-code")!)
        XCTAssertTrue(model.confirmationPending)
        XCTAssertFalse(model.isBusy)
        XCTAssertNil(model.verifiedUserID)
        XCTAssertEqual(model.message, .invalidCallback)
        model.leaveConfirmation()
        XCTAssertFalse(model.confirmationPending)
    }

    @MainActor func testLeavingConfirmationCannotClearVerifiedIdentity() async {
        let identity = UUID()
        let model = AuthenticationModel(service: StubAuthentication(identity: identity))
        await model.restore()
        model.leaveConfirmation()
        await model.resendConfirmation()
        XCTAssertEqual(model.verifiedUserID, identity)
        XCTAssertFalse(model.confirmationPending)
        XCTAssertFalse(model.isBusy)
    }

    @MainActor func testConfirmationCallbackWaitsForStartupRestore() async {
        let started = expectation(description: "restore started")
        let handled = expectation(description: "callback handled")
        let identity = UUID()
        let service = PausedRestore(started: started, handled: handled, identity: identity)
        let model = AuthenticationModel(service: service)
        let restore = Task { await model.restore() }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(model.isBusy)
        XCTAssertFalse(model.confirmationPending)
        XCTAssertNil(model.verifiedUserID)
        await model.callback(URL(string: "scout://auth/callback?code=test-code")!)
        XCTAssertNil(model.verifiedUserID)
        await service.resume()
        await restore.value
        await fulfillment(of: [handled], timeout: 2)
        for _ in 0..<100 where model.isBusy { await Task.yield() }
        XCTAssertEqual(model.verifiedUserID, identity)
    }

    @MainActor func testCallbackDuringSignOutCannotRestoreIdentity() async {
        let started = expectation(description: "signout started")
        let service = PausedSignOut(started: started)
        let model = AuthenticationModel(service: service)
        await model.restore()
        XCTAssertNotNil(model.verifiedUserID)
        let signout = Task { await model.signOut() }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(model.isBusy)
        XCTAssertFalse(model.confirmationPending)
        XCTAssertNil(model.verifiedUserID)
        await model.callback(URL(string: "scout://auth/callback?code=test-code")!)
        await service.resume()
        await signout.value
        let callbacks = await service.callbacks
        XCTAssertEqual(callbacks, 0)
        XCTAssertNil(model.verifiedUserID)
        XCTAssertFalse(model.isBusy)
    }

}

private struct StubAuthentication: SessionAuthenticating {
    let identity: UUID?
    func signIn(email: String, password: String) async throws -> UUID {
        guard let identity else { throw AuthenticationFailure.identityMismatch }; return identity
    }
    func restore() async throws -> UUID? { identity }
    func handleCallback(_ url: URL) async throws -> UUID { throw AuthenticationFailure.invalidCallback }
    func signOut() async throws {}
}

private actor SignupStub: AccountCreating {
    var signups = 0
    var resends = 0
    func signUp(email: String, password: String) async throws -> SignupOutcome { signups += 1; return .confirmationPending }
    func resendConfirmation(email: String) async throws { resends += 1 }
    func signIn(email: String, password: String) async throws -> UUID { throw AuthenticationFailure.invalidCredentials }
    func restore() async throws -> UUID? { nil }
    func handleCallback(_ url: URL) async throws -> UUID { throw AuthenticationFailure.invalidCallback }
    func signOut() async throws {}
}

private actor PausedRestore: SessionAuthenticating {
    let started: XCTestExpectation
    let handled: XCTestExpectation
    let identity: UUID
    private var continuation: CheckedContinuation<UUID?, Never>?
    init(started: XCTestExpectation, handled: XCTestExpectation, identity: UUID) {
        self.started = started; self.handled = handled; self.identity = identity
    }
    func restore() async throws -> UUID? {
        await withCheckedContinuation { continuation in self.continuation = continuation; started.fulfill() }
    }
    func resume() { continuation?.resume(returning: nil); continuation = nil }
    func handleCallback(_ url: URL) async throws -> UUID { handled.fulfill(); return identity }
    func signIn(email: String, password: String) async throws -> UUID { identity }
    func signOut() async throws {}
}

private actor PausedSignOut: SessionAuthenticating {
    let started: XCTestExpectation
    var callbacks = 0
    private var continuation: CheckedContinuation<Void, Never>?
    init(started: XCTestExpectation) { self.started = started }
    func restore() async throws -> UUID? { UUID() }
    func signOut() async throws {
        await withCheckedContinuation { continuation in self.continuation = continuation; started.fulfill() }
    }
    func resume() { continuation?.resume(); continuation = nil }
    func handleCallback(_ url: URL) async throws -> UUID { callbacks += 1; return UUID() }
    func signIn(email: String, password: String) async throws -> UUID { UUID() }
}
