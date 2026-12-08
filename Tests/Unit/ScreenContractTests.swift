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
    func testSharedCompositionVariants() throws {
        for name in ["anonymous", "signup-unavailable", "alternate-layout", "resume-onboarding", "resume-not-entitled", "onboarding-complete"] {
            let document = try ScreenDocument.decode(fixture("composition-" + name), capability: .composition)
            XCTAssertEqual(document.permitsRendering(sessionVerified: false), ["anonymous", "signup-unavailable", "alternate-layout"].contains(name), name)
            XCTAssertTrue(document.permitsRendering(sessionVerified: true), name)
        }
        let withSignup = try ScreenDocument.decode(fixture("composition-anonymous"), capability: .composition)
        let withoutSignup = try ScreenDocument.decode(fixture("composition-signup-unavailable"), capability: .composition)
        guard case let .actions(_, present, _) = withSignup.root.children.last?.content,
              case let .actions(_, absent, _) = withoutSignup.root.children.last?.content else { return XCTFail("Expected explicit action groups") }
        XCTAssertNotNil(present); XCTAssertNil(absent)
    }
    func testSharedCompositionNegativesFailClosed() throws {
        for name in ["too-deep", "nested-navigation", "credential-value", "unsafe-navigation", "duplicate-form", "duplicate-field", "duplicate-id", "nested-footer", "missing-form", "duplicate-footer", "unknown-component"] {
            XCTAssertThrowsError(try ScreenDocument.decode(fixture("composition-invalid-" + name), capability: .composition), name)
        }
    }
    private func composition() throws -> [String: Any] {
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture()) as? [String: Any])
        var root = try XCTUnwrap((raw["components"] as? [[String: Any]])?.first)
        root["parameters"] = ["screenId": "alternate-login", "requiredNativeState": "public"]
        var children = try XCTUnwrap(root["components"] as? [[String: Any]])
        var actions = try XCTUnwrap(children[3]["parameters"] as? [String: Any])
        actions["placement"] = "footer"; children[3]["parameters"] = actions
        root["components"] = children; raw["components"] = [root]
        raw["template"] = ["id": "experiment_b", "revision": 7]
        return raw
    }
    private func decodeComposition(_ raw: [String: Any]) throws -> ScreenDocument {
        try ScreenDocument.decode(JSONSerialization.data(withJSONObject: raw), capability: .composition)
    }
    func testCompositionPreservesReorderingNestingAndExplicitFooter() throws {
        var raw = try composition()
        var root = try XCTUnwrap((raw["components"] as? [[String: Any]])?.first)
        let children = try XCTUnwrap(root["components"] as? [[String: Any]])
        var form = children[2]
        form["components"] = Array(try XCTUnwrap(form["components"] as? [[String: Any]]).reversed())
        let stack: [String: Any] = ["item": "AuthStack", "id": "layout.body", "version": 1,
                                   "parameters": ["spacing": "compact"], "components": [form, children[1]]]
        root["components"] = [children[3], stack, children[0]]; raw["components"] = [root]
        let document = try decodeComposition(raw)
        XCTAssertEqual(document.root.children.map(\.id), ["auth.actions", "layout.body", "auth.navigation"])
        XCTAssertTrue(document.root.children[0].isFooter)
        XCTAssertEqual(document.root.children[1].children.map(\.id), ["auth.form", "auth.introduction"])
        XCTAssertEqual(document.root.children[1].children[0].children.map(\.id), ["auth.password", "auth.email"])
    }
    func testConditionalOmissionAndIndependentNativeGate() throws {
        var raw = try composition()
        var root = try XCTUnwrap((raw["components"] as? [[String: Any]])?.first)
        let notice: [String: Any] = ["item": "AuthNotice", "id": "auth.notice", "version": 1,
                                    "parameters": ["title": "Account status", "detail": "Continue when verified.", "tone": "info"]]
        root["components"] = [notice]
        root["parameters"] = ["screenId": "account-status", "requiredNativeState": "sessionVerified"]
        raw["components"] = [root]
        let document = try decodeComposition(raw)
        XCTAssertEqual(document.root.children.count, 1)
        XCTAssertFalse(document.permitsRendering(sessionVerified: false))
        XCTAssertTrue(document.permitsRendering(sessionVerified: true))
    }
    func testInvalidNestedFooterAndUnknownConditionalNodeFailClosed() throws {
        var raw = try composition()
        var root = try XCTUnwrap((raw["components"] as? [[String: Any]])?.first)
        let children = try XCTUnwrap(root["components"] as? [[String: Any]])
        root["components"] = [["item": "AuthStack", "id": "layout.body", "version": 1,
                               "parameters": ["spacing": "regular"], "components": [children[3]]]]
        raw["components"] = [root]
        XCTAssertThrowsError(try decodeComposition(raw))
        root["components"] = [["item": "Unknown", "id": "optional.node", "version": 1,
                               "parameters": ["visible": false]]]
        raw["components"] = [root]
        XCTAssertThrowsError(try decodeComposition(raw))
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
