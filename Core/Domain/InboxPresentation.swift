import Foundation

public enum InboxPart: String, CaseIterable, Sendable {
    case updatesHeading, sectionHeading, filter, selectedFilter, updateCard, starter, row, messageBanner
}

public struct InboxPresentation: Sendable {
    public let tokens: ComponentPresentation
    public let fontSize, secondarySize, cornerRadius: Int?

    init(_ raw: Any, part: InboxPart) throws {
        var values = try SwipeJSON.object(raw)
        var keys: Set<String> = ["fontSize", "foreground", "padding"]
        switch part {
        case .updatesHeading, .sectionHeading: break
        case .filter, .selectedFilter: keys.formUnion(["background", "cornerRadius"])
        default:
            keys.formUnion(["background", "cornerRadius", "secondarySize", "secondaryForeground", "spacing"])
            if part != .starter { keys.insert("accent") }
        }
        try SwipeJSON.keys(values, required: [], optional: keys)
        func number(_ key: String, _ range: ClosedRange<Int>) throws -> Int? {
            try values.removeValue(forKey: key).map { try SwipeJSON.integer($0, range: range) }
        }
        fontSize = try number("fontSize", 10...30)
        secondarySize = try number("secondarySize", 10...30)
        cornerRadius = try number("cornerRadius", 0...32)
        tokens = try ComponentPresentation.decode(values, component: "AuthNotice")
    }
}
