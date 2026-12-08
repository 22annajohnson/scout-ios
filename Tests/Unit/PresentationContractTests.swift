import Foundation
import ScoutDomain
import XCTest

final class PresentationContractTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: XCTUnwrap(Bundle.main.url(forResource: "presentation-" + name, withExtension: "json")))
    }
    func testSharedStyledFixturesAndBackendProgressText() throws {
        for name in ["default", "alternate"] {
            _ = try ScreenDocument.decode(fixture(name), capability: .styledComposition)
        }
        let document = try ScreenDocument.decode(fixture("alternate"), capability: .styledComposition)
        XCTAssertEqual(document.root.presentation.padding?.leading, 32)
        let intro = try XCTUnwrap(document.root.children.first { $0.id == "auth.introduction" })
        XCTAssertEqual(intro.presentation.foreground, .cyan)
        XCTAssertEqual(intro.presentation.alignment, .center)
        XCTAssertEqual(intro.presentation.spacing, 20)
        let progress = try XCTUnwrap(document.root.children.first { $0.id == "auth.progress" })
        guard case let .progress(label, accessibility, current, total) = progress.content else { return XCTFail("Missing progress") }
        XCTAssertEqual(label, "YOUR SETUP / 2 OF 4")
        XCTAssertEqual(accessibility, "Your setup, step two of four")
        XCTAssertEqual(current, 2); XCTAssertEqual(total, 4)
    }
    func testOmittedPresentationUsesNativeDefaults() throws {
        // The same independently authored nesting example is valid under v2 without styles.
        let data = try ContractTestSupport.fixture("composition-alternate-layout")
        let document = try ScreenDocument.decode(data, capability: .styledComposition)
        func checkDefaults(_ node: ScreenNode) {
            XCTAssertNil(node.presentation.foreground)
            XCTAssertNil(node.presentation.padding)
            XCTAssertNil(node.presentation.spacing)
            node.children.forEach(checkDefaults)
        }
        checkDefaults(document.root)
    }
    func testSharedUnknownTokenBoundary() throws {
        _ = try ScreenDocument.decode(fixture("alternate"), capability: .styledComposition)
        ContractTestSupport.rejects(try fixture("invalid-unknown-token"), expected: .unsupported,
            { try ScreenDocument.decode($0, capability: .styledComposition) }, name: "shared unknown token")
    }
    func testPresentationInvalidMutations() throws {
        let valid = try fixture("alternate")
        _ = try ScreenDocument.decode(valid, capability: .styledComposition)
        func style(_ nodeID: String, _ key: String, _ value: Any) throws -> Data {
            try ContractTestSupport.edit(valid, nodeID: nodeID) { node in
                var presentation = try XCTUnwrap(node["presentation"] as? [String: Any])
                presentation[key] = value; node["presentation"] = presentation
            }
        }
        let zeroPadding = ["top": 0, "leading": 0, "bottom": 0, "trailing": 0]
        var excessivePadding = zeroPadding; excessivePadding["top"] = 49
        var negativePadding = zeroPadding; negativePadding["leading"] = -1
        let nestedProgress = try ContractTestSupport.edit(valid, nodeID: "auth.login") { root in
            var children = try XCTUnwrap(root["components"] as? [[String: Any]])
            let progressIndex = try XCTUnwrap(children.firstIndex { $0["item"] as? String == "AuthProgress" })
            let progress = children.remove(at: progressIndex)
            root["components"] = children
            // Insertion is performed separately below so the mutation utility never silently misses its target.
            root["testProgress"] = progress
        }
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: nestedProgress) as? [String: Any])
        var roots = try XCTUnwrap(raw["components"] as? [[String: Any]])
        let progress = try XCTUnwrap(roots[0].removeValue(forKey: "testProgress") as? [String: Any])
        raw["components"] = roots
        let progressInForm = try ContractTestSupport.edit(JSONSerialization.data(withJSONObject: raw), nodeID: "auth.form") { node in
            var fields = try XCTUnwrap(node["components"] as? [[String: Any]])
            fields.append(progress); node["components"] = fields
        }
        let cases: [(String, ScreenFailure, Data)] = [
            ("excess-spacing", .invalidResponse, try style("auth.introduction", "spacing", 33)),
            ("fractional-spacing", .invalidResponse, try style("auth.introduction", "spacing", 1.5)),
            ("excess-padding", .invalidResponse, try style("auth.introduction", "padding", excessivePadding)),
            ("negative-padding", .invalidResponse, try style("auth.introduction", "padding", negativePadding)),
            ("unknown-property", .invalidResponse, try style("auth.introduction", "css", "anything")),
            ("wrong-component-field", .invalidResponse, try style("auth.navigation", "spacing", 8)),
            ("raw-color", .unsupported, try style("auth.introduction", "foreground", "#ff0000")),
            ("progress-in-form", .invalidResponse, progressInForm),
            ("progress-missing-label", .invalidResponse, try ContractTestSupport.parameter(valid, nodeID: "auth.progress", key: "label", value: nil)),
            ("progress-zero-total", .invalidResponse, try ContractTestSupport.parameter(valid, nodeID: "auth.progress", key: "total", value: 0)),
            ("progress-range", .invalidResponse, try ContractTestSupport.parameter(valid, nodeID: "auth.progress", key: "current", value: 5)),
            ("gradient-without-start", .invalidResponse, try ContractTestSupport.edit(valid, nodeID: "auth.actions") { node in
                var parameters = try XCTUnwrap(node["parameters"] as? [String: Any])
                var primary = try XCTUnwrap(parameters["primary"] as? [String: Any])
                primary["presentation"] = ["backgroundEnd": "accent.mint"]
                parameters["primary"] = primary; node["parameters"] = parameters
            })
        ]
        for (name, expected, data) in cases {
            ContractTestSupport.rejects(data, expected: expected,
                { try ScreenDocument.decode($0, capability: .styledComposition) }, name: name)
        }
    }
    func testStyleCapabilityMustBeNegotiated() throws {
        XCTAssertThrowsError(try ScreenDocument.decode(fixture("default"), capability: .composition))
        XCTAssertThrowsError(try ScreenDocument.decode(fixture("alternate"), capability: .legacyAuth))
    }
}
