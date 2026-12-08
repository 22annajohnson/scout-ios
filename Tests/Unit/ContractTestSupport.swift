import Foundation
import ScoutDomain
import XCTest

/// Test edits are explicit requirements, not generated from the production decoder.
enum ContractTestSupport {
    static func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "json")))
    }

    static func edit(_ data: Data, nodeID: String, _ transform: (inout [String: Any]) throws -> Void) throws -> Data {
        var matches = 0
        func visit(_ raw: Any) throws -> Any {
            if let array = raw as? [Any] { return try array.map(visit) }
            guard var object = raw as? [String: Any] else { return raw }
            if object["id"] as? String == nodeID {
                matches += 1
                try transform(&object)
            } else {
                for key in object.keys { object[key] = try visit(object[key]!) }
            }
            return object
        }
        let result = try visit(JSONSerialization.jsonObject(with: data))
        XCTAssertEqual(matches, 1, "Mutation must target exactly one node: \(nodeID)")
        guard matches == 1 else { throw NSError(domain: "InvalidTestMutation", code: 1) }
        return try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
    }

    static func parameter(_ data: Data, nodeID: String, key: String, value: Any?) throws -> Data {
        try edit(data, nodeID: nodeID) { node in
            var parameters = try XCTUnwrap(node["parameters"] as? [String: Any])
            parameters[key] = value
            node["parameters"] = parameters
        }
    }

    static func rejects(_ data: Data, expected: ScreenFailure, _ decode: (Data) throws -> ScreenDocument,
                        name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try decode(data), name, file: file, line: line) { error in
            XCTAssertEqual(error as? ScreenFailure, expected, "\(name): unexpected failure \(error)", file: file, line: line)
        }
    }
}
