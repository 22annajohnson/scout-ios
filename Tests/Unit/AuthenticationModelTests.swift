import Foundation
import ScoutDomain
import ScoutFeatures
import XCTest

final class AuthenticationModelTests: XCTestCase {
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
        XCTAssertNotNil(model.message)
        XCTAssertFalse(model.isBusy)
        XCTAssertEqual(form.password, "")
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
