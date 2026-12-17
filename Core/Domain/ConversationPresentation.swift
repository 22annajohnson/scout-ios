import Foundation

public struct ConversationPresentation: Equatable, Sendable {
    public struct Header: Equatable, Sendable {
        public let name, subtitle, backLabel: String
        public let showAvatar, showSafety: Bool
        public let presentation: ComponentPresentation
    }

    public struct Node: Equatable, Sendable, Identifiable {
        public let id: String
        public let component: PortableComponent
        public let presentation: ComponentPresentation
        public let children: [Node]
    }

    public let copy: ConversationCopy
    public let header: Header
    public let emptyState: Node

    public static func decode(header: Any?, emptyState: Any?, copy: Any?) throws -> Self {
        let node = try SwipeJSON.object(header)
        try SwipeJSON.keys(node, required: ["item", "version", "id", "parameters"], optional: ["presentation"])
        guard node["item"] as? String == "ConversationHeader" else { throw ScreenFailure.unsupported }
        _ = try SwipeJSON.integer(node["version"], range: 1...1)
        let p = try SwipeJSON.object(node["parameters"])
        try SwipeJSON.keys(p, required: ["name", "subtitle", "backLabel", "showAvatar", "showSafety"])
        let heading = try Header(name: SwipeJSON.string(p["name"], max: 80),
            subtitle: SwipeJSON.string(p["subtitle"], max: 120),
            backLabel: SwipeJSON.string(p["backLabel"], max: 120),
            showAvatar: SwipeJSON.boolean(p["showAvatar"]), showSafety: SwipeJSON.boolean(p["showSafety"]),
            presentation: ComponentPresentation.decode(node["presentation"], component: "ProfileDetails"))
        guard !heading.showSafety else { throw ScreenFailure.unsupported }
        var ids = Set([try SwipeJSON.identifier(node["id"])])
        func parse(_ raw: Any?, depth: Int) throws -> Node {
            guard depth <= 6, ids.count <= 100 else { throw ScreenFailure.invalidResponse }
            let item = try PresentationRegistry.decode(SwipeJSON.object(raw))
            guard ids.insert(item.id).inserted else { throw ScreenFailure.invalidResponse }
            return try Node(id: item.id, component: item.component, presentation: item.style,
                children: item.children.map { try parse($0, depth: depth + 1) })
        }
        return try Self(copy: ConversationCopy.decode(copy), header: heading, emptyState: parse(emptyState, depth: 1))
    }
}

public struct ConversationCopy: Equatable, Sendable {
    public enum Key: String, CaseIterable, Sendable {
        case earlierMessages, today, sendFailedRetry, placeholder, sendLabel, tooLong, photosDisabled
        case loadFailedRetry, unavailable, backLabel
    }
    private let values: [Key: String]
    public subscript(key: Key) -> String { values[key] ?? "" }

    public static func decode(_ raw: Any?) throws -> Self {
        let object = try SwipeJSON.object(raw)
        try SwipeJSON.keys(object, required: Set(Key.allCases.map(\.rawValue)))
        var values = [Key: String]()
        for key in Key.allCases {
            values[key] = try SwipeJSON.string(object[key.rawValue], max: 240)
        }
        return Self(values: values)
    }
}
