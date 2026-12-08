import Foundation
import ScoutDomain
import ScoutFeatures
import XCTest

final class ScreenContractTests: XCTestCase {
    private func fixture(_ name: String = "auth-login") throws -> Data {
        let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "json"))
        return try Data(contentsOf: url)
    }
    func testCanonicalBackendFixtureDecodes() throws {
        let document = try ScreenDocument.decode(fixture())
        XCTAssertEqual(document.root.id, "auth.login")
        XCTAssertEqual(document.root.children.count, 4)
        XCTAssertEqual(document.root.children[2].children.count, 2)
    }
    func testSharedNegativeFixturesFailClosed() throws {
        _ = try ScreenDocument.decode(fixture())
        for (name, expected) in [("unknown-component", ScreenFailure.unsupported),
                                 ("credential-value", .invalidResponse), ("unsafe-navigation", .unsupported)] {
            ContractTestSupport.rejects(try fixture(name), expected: expected,
                { try ScreenDocument.decode($0) }, name: name)
        }
    }
    func testLegacyInvalidMutations() throws {
        let valid = try fixture()
        _ = try ScreenDocument.decode(valid)
        let cases: [(String, ScreenFailure, Data)] = [
            ("duplicate-id", .invalidResponse, try ContractTestSupport.edit(valid, nodeID: "auth.email") { $0["id"] = "auth.password" }),
            ("unknown-action", .unsupported, try ContractTestSupport.edit(valid, nodeID: "auth.actions") { node in
                var p = try XCTUnwrap(node["parameters"] as? [String: Any])
                var button = try XCTUnwrap(p["primary"] as? [String: Any])
                button["action"] = ["kind": "native", "operation": "auth.deleteAccount"]
                p["primary"] = button; node["parameters"] = p
            })
        ]
        for (name, expected, data) in cases {
            ContractTestSupport.rejects(data, expected: expected, { try ScreenDocument.decode($0) }, name: name)
        }
    }
    func testOversizedNonJSONAndFutureVersionRejected() throws {
        XCTAssertThrowsError(try ScreenDocument.decode(Data(repeating: 32, count: 65_537)))
        XCTAssertThrowsError(try ScreenDocument.decode(Data("<html>upstream failure</html>".utf8)))
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture()) as? [String: Any])
        raw["version"] = 2
        XCTAssertThrowsError(try ScreenDocument.decode(JSONSerialization.data(withJSONObject: raw)))
    }
    func testCallbackOnlyAcceptsExactPKCERoute() {
        XCTAssertTrue(AuthCallback.accepts(URL(string: "scout://auth/callback?code=abc")!))
        for url in ["https://auth/callback?code=a", "scout://evil/callback?code=a", "scout://auth/other?code=a",
                    "scout://auth/callback#access_token=secret", "scout://auth/callback?code=a&code=b",
                    "scout://auth/callback?error=expired", "scout://auth/callback?code="] {
            XCTAssertFalse(AuthCallback.accepts(URL(string: url)!), url)
        }
    }
    @MainActor func testNativeCredentialsAreClearedOnExit() {
        let form = NativeFormState()
        form.email = "player@example.com"; form.password = "test-only"; form.passwordConfirmation = "test-only"
        form.clearPasswords()
        XCTAssertEqual(form.email, "player@example.com")
        XCTAssertEqual(form.password, ""); XCTAssertEqual(form.passwordConfirmation, "")
        form.clear(); XCTAssertEqual(form.email, "")
    }
    @MainActor func testResetRejectsLateResponse() async throws {
        let provider = SuspendedProvider(document: try ScreenDocument.decode(fixture()))
        let model = ScreenHostModel(provider: provider)
        let request = Task { await model.load() }
        await provider.waitUntilStarted()
        model.reset()
        await provider.finish()
        await request.value
        XCTAssertEqual(model.state, .idle)
    }
}

private actor SuspendedProvider: ScreenProviding {
    let document: ScreenDocument
    private var continuation: CheckedContinuation<ScreenDocument, Error>?
    init(document: ScreenDocument) { self.document = document }
    func loginScreen() async throws -> ScreenDocument {
        try await withCheckedThrowingContinuation { continuation = $0 }
    }
    func waitUntilStarted() async { while continuation == nil { await Task.yield() } }
    func finish() { continuation?.resume(returning: document); continuation = nil }
}
