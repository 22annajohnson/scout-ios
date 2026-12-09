import Foundation
import ScoutDomain
import ScoutFeatures
import XCTest

final class PasswordRecoveryTests: XCTestCase {
    @MainActor func testResetAcknowledgementIsNotIdentityAndResendUsesNativeEmail() async {
        let service = RecoveryStub()
        let model = AuthenticationModel(service: service)
        let form = NativeFormState(); form.email = "player@example.com"
        await model.sendPasswordReset(form: form)
        XCTAssertEqual(model.recoveryState, .resetRequested)
        XCTAssertNil(model.verifiedUserID)
        form.email = "another@example.com"
        await model.sendPasswordReset(form: form)
        let emails = await service.emails
        XCTAssertEqual(emails, ["player@example.com", "player@example.com"])
        await model.leaveRecovery()
        XCTAssertEqual(model.recoveryState, .none)
        XCTAssertNil(model.verifiedUserID)
    }

    @MainActor func testOnlyNativeRecoveryCallbackUnlocksUpdateAndSuccessClearsPasswords() async {
        let service = RecoveryStub()
        let model = AuthenticationModel(service: service)
        let form = NativeFormState(); form.password = "new-test-password"; form.passwordConfirmation = form.password
        await model.updatePassword(form: form)
        var updates = await service.updates
        XCTAssertEqual(updates, 0)
        form.email = "player@example.com"
        await model.sendPasswordReset(form: form)
        await model.callback(URL(string: "scout://auth/callback?code=test-recovery-code")!)
        XCTAssertEqual(model.recoveryState, .passwordRecovery)
        XCTAssertNil(model.verifiedUserID)
        form.password = "new-test-password"; form.passwordConfirmation = "different"
        await model.updatePassword(form: form)
        XCTAssertEqual(model.message, .passwordMismatch)
        form.passwordConfirmation = form.password
        await model.updatePassword(form: form)
        updates = await service.updates
        XCTAssertEqual(updates, 1)
        XCTAssertEqual(model.recoveryState, .passwordUpdated)
        XCTAssertNil(model.verifiedUserID)
        XCTAssertEqual(form.password, "")
        XCTAssertEqual(form.passwordConfirmation, "")
        await model.updatePassword(form: form)
        let afterCompletion = await service.updates
        XCTAssertEqual(afterCompletion, 1)
    }

    @MainActor func testOrdinaryRestoredSessionCannotUnlockPasswordUpdate() async {
        let id = UUID()
        let service = RecoveryStub(flow: .verified(id))
        let model = AuthenticationModel(service: service)
        await model.restore()
        let form = NativeFormState(); form.password = "test-password"; form.passwordConfirmation = form.password
        await model.updatePassword(form: form)
        XCTAssertEqual(model.verifiedUserID, id)
        XCTAssertEqual(model.recoveryState, .none)
        let updates = await service.updates
        XCTAssertEqual(updates, 0)
    }

    @MainActor func testRelaunchRestoresRecoveryWithoutGrantingVerifiedSessionAndExpiryClosesIt() async {
        let service = RecoveryStub(flow: .passwordRecovery)
        let model = AuthenticationModel(service: service)
        await model.restore()
        XCTAssertEqual(model.recoveryState, .passwordRecovery)
        XCTAssertNil(model.verifiedUserID)
        await service.expire()
        let form = NativeFormState(); form.password = "test-password"; form.passwordConfirmation = form.password
        await model.updatePassword(form: form)
        XCTAssertEqual(model.recoveryState, .recoveryExpired)
        XCTAssertEqual(model.message, .recoveryExpired)
        XCTAssertNil(model.verifiedUserID)
    }
}

private actor RecoveryStub: PasswordRecovering {
    var flow: NativeAuthSession
    var emails: [String] = []
    var updates = 0
    init(flow: NativeAuthSession = .signedOut) { self.flow = flow }
    func requestPasswordReset(email: String) { emails.append(email); flow = .resetRequested(email: email) }
    func restoreFlow() -> NativeAuthSession { flow }
    func callbackFlow(_ url: URL) -> NativeAuthSession { flow = .passwordRecovery; return flow }
    func updatePassword(_ password: String) throws {
        guard flow == .passwordRecovery else { throw AuthenticationFailure.expired }
        updates += 1; flow = .passwordUpdated
    }
    func cancelRecovery() { flow = .signedOut }
    func expire() { flow = .recoveryExpired }
    func signIn(email: String, password: String) -> UUID { UUID() }
    func restore() -> UUID? { nil }
    func handleCallback(_ url: URL) throws -> UUID { throw AuthenticationFailure.invalidCallback }
    func signOut() { flow = .signedOut }
}
