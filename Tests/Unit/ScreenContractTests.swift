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
    func testSharedCompositionExampleAndFooterBoundary() throws {
        let document = try ScreenDocument.decode(fixture("composition-alternate-layout"), capability: .composition)
        XCTAssertTrue(document.permitsRendering(sessionVerified: false))
        ContractTestSupport.rejects(try fixture("composition-invalid-nested-footer"), expected: .invalidResponse,
            { try ScreenDocument.decode($0, capability: .composition) }, name: "shared nested footer")
    }
    func testCompositionInvalidMutations() throws {
        let valid = try JSONSerialization.data(withJSONObject: composition())
        _ = try ScreenDocument.decode(valid, capability: .composition)
        let root = try XCTUnwrap((try JSONSerialization.jsonObject(with: valid) as? [String: Any])?["components"] as? [[String: Any]])[0]
        let children = try XCTUnwrap(root["components"] as? [[String: Any]])
        let navigation = children[0], introduction = children[1], form = children[2], actions = children[3]
        func withChildren(_ nodes: [[String: Any]]) throws -> Data {
            try ContractTestSupport.edit(valid, nodeID: "auth.login") { $0["components"] = nodes }
        }
        func stack(_ child: [String: Any], id: String = "test.stack") -> [String: Any] {
            ["item": "AuthStack", "id": id, "version": 1, "parameters": ["spacing": "regular"], "components": [child]]
        }
        var extraForm = form
        extraForm["id"] = "test.form"
        extraForm["components"] = try XCTUnwrap(form["components"] as? [[String: Any]]).enumerated().map { index, field in
            var copy = field; copy["id"] = "test.field\(index)"; return copy
        }
        var extraFooter = actions; extraFooter["id"] = "test.footer"
        var deep = introduction
        for index in 0..<6 { deep = stack(deep, id: "test.depth\(index)") }
        let cases: [(String, ScreenFailure, Data)] = [
            ("duplicate-form", .invalidResponse, try withChildren(children + [extraForm])),
            ("duplicate-footer", .invalidResponse, try withChildren(children + [extraFooter])),
            ("nested-navigation", .invalidResponse, try withChildren([stack(navigation), introduction, form, actions])),
            ("missing-form", .invalidResponse, try withChildren([navigation, introduction, actions])),
            ("too-deep", .invalidResponse, try withChildren([navigation, deep, form, actions])),
            ("duplicate-field", .invalidResponse, try ContractTestSupport.parameter(valid, nodeID: "auth.email", key: "field", value: "password")),
            ("duplicate-id", .invalidResponse, try ContractTestSupport.edit(valid, nodeID: "auth.email") { $0["id"] = "auth.password" }),
            ("credential-value", .invalidResponse, try ContractTestSupport.parameter(valid, nodeID: "auth.password", key: "value", value: "forbidden")),
            ("unknown-component", .unsupported, try ContractTestSupport.edit(valid, nodeID: "auth.introduction") { $0["item"] = "UnknownRequiredNode" }),
            ("unsafe-navigation", .unsupported, try ContractTestSupport.edit(valid, nodeID: "auth.actions") { node in
                var p = try XCTUnwrap(node["parameters"] as? [String: Any])
                p["secondary"] = ["label": "Unsafe", "action": ["kind": "navigate", "destination": "https://example.invalid"]]
                node["parameters"] = p
            })
        ]
        for (name, expected, data) in cases {
            ContractTestSupport.rejects(data, expected: expected,
                { try ScreenDocument.decode($0, capability: .composition) }, name: name)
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
        ContractTestSupport.rejects(try JSONSerialization.data(withJSONObject: raw), expected: .invalidResponse,
            { try ScreenDocument.decode($0, capability: .composition) }, name: "nested footer")
        root["components"] = [["item": "Unknown", "id": "optional.node", "version": 1,
                               "parameters": ["visible": false]]]
        raw["components"] = [root]
        ContractTestSupport.rejects(try JSONSerialization.data(withJSONObject: raw), expected: .unsupported,
            { try ScreenDocument.decode($0, capability: .composition) }, name: "unknown conditional node")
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
