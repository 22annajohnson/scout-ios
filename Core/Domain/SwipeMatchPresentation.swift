import Foundation

public struct SwipeMatchPortraits: Equatable, Sendable {
    public let currentPlayerLabel, currentPlayerStatus, candidateName, candidateSportLabel: String
    public let candidatePhotoID: UUID
}
public struct SwipeMatchNode: Equatable, Sendable, Identifiable {
    public enum Content: Equatable, Sendable {
        case portable(PortableComponent)
        case screen, stack(Int, leadingPlay: Bool), text(String, role: String), header(closeLabel: String)
        case portraits(SwipeMatchPortraits)
        case actions(label: String, style: ComponentPresentation)
    }
    public let id: String
    public let content: Content
    public let presentation: ComponentPresentation
    public let children: [SwipeMatchNode]
    static func decode(_ raw: Any?, candidateID: UUID, photos: Set<UUID>, portable: Bool = false) throws -> Self {
        let document = try SwipeJSON.document(raw)
        var parser = MatchParser(portable: portable, candidateID: candidateID, photos: photos)
        let root = try parser.node(document, parent: nil, depth: 1)
        guard !parser.singletons.isDisjoint(with: ["MatchHeader", "MatchActions"]) else { throw ScreenFailure.invalidResponse }
        return root
    }
}
private struct MatchParser {
    var portable = false
    let candidateID: UUID
    let photos: Set<UUID>
    var ids: Set<String> = []
    var singletons: Set<String> = []
    mutating func node(_ raw: Any, parent: String?, depth: Int) throws -> SwipeMatchNode {
        guard depth <= 6, ids.count < 100 else { throw ScreenFailure.invalidResponse }
        let value = try SwipeJSON.object(raw)
        let item = try SwipeJSON.string(value["item"], max: 80)
        if portable, PresentationRegistry.accepts(item, parent: parent) {
            let shared = try PresentationRegistry.decode(value)
            guard ids.insert(shared.id).inserted else { throw ScreenFailure.invalidResponse }
            var children: [SwipeMatchNode] = []
            for child in shared.children { children.append(try node(child, parent: "Stack", depth: depth + 1)) }
            return .init(id: shared.id, content: .portable(shared.component), presentation: shared.style, children: children)
        }
        let allowed: Set<String> = parent == nil ? ["MatchScreen"] : parent == "MatchScreen" ? ["MatchHeader", "MatchActions", "MatchPortraits", "Text", "Stack"] : parent == "Stack" ? ["MatchPortraits", "Text", "Stack"] : []
        guard allowed.contains(item) else { throw ScreenFailure.unsupported }
        let container = item == "MatchScreen" || item == "Stack"
        try SwipeJSON.keys(value, required: container ? ["item", "id", "version", "parameters", "components"] : ["item", "id", "version", "parameters"], optional: ["presentation"])
        let id = try SwipeJSON.identifier(value["id"])
        guard ids.insert(id).inserted else { throw ScreenFailure.invalidResponse }
        if ["MatchHeader", "MatchActions", "MatchPortraits"].contains(item) {
            guard singletons.insert(item).inserted else { throw ScreenFailure.invalidResponse }
        }
        _ = try SwipeJSON.integer(value["version"], range: 1...1)
        let p = try SwipeJSON.object(value["parameters"])
        let content: SwipeMatchNode.Content
        var alias = "AuthStack"
        switch item {
        case "MatchScreen":
            try SwipeJSON.keys(p, required: ["candidateId", "requiredNativeState"])
            guard try SwipeJSON.uuid(p["candidateId"]) == candidateID, p["requiredNativeState"] as? String == "matchConfirmed" else { throw ScreenFailure.invalidResponse }
            content = .screen; alias = "AuthScreen"
        case "Stack":
            try SwipeJSON.keys(p, required: ["spacing"], optional: ["leadingIcon"])
            guard let key = p["spacing"] as? String, let spacing = ["compact": 8, "regular": 16, "spacious": 24][key] else { throw ScreenFailure.unsupported }
            guard p["leadingIcon"] == nil || p["leadingIcon"] as? String == "play" else { throw ScreenFailure.unsupported }
            content = .stack(spacing, leadingPlay: p["leadingIcon"] != nil)
        case "Text":
            try SwipeJSON.keys(p, required: ["text", "role"])
            let role = try SwipeJSON.string(p["role"], max: 80)
            guard ["caption", "body", "headline", "label", "display"].contains(role) else { throw ScreenFailure.unsupported }
            content = try .text(SwipeJSON.string(p["text"], max: 500), role: role); alias = "AuthIntroduction"
        case "MatchHeader":
            try SwipeJSON.keys(p, required: ["brand", "variant", "width", "close"])
            guard p["brand"] as? String == "SCOUT", p["variant"] as? String == "white" else { throw ScreenFailure.unsupported }
            _ = try SwipeJSON.integer(p["width"], range: 100...100)
            let close = try button(p["close"], styled: false)
            content = .header(closeLabel: close.0); alias = "AuthNavigation"
        case "MatchPortraits":
            try SwipeJSON.keys(p, required: ["currentPlayerLabel", "currentPlayerStatus", "candidateName", "candidateSportLabel", "candidatePhotoId"])
            let photoID = try SwipeJSON.uuid(p["candidatePhotoId"])
            guard photos.contains(photoID) else { throw ScreenFailure.invalidResponse }
            content = try .portraits(.init(currentPlayerLabel: SwipeJSON.string(p["currentPlayerLabel"], max: 80), currentPlayerStatus: SwipeJSON.string(p["currentPlayerStatus"], max: 80), candidateName: SwipeJSON.string(p["candidateName"], max: 80), candidateSportLabel: SwipeJSON.string(p["candidateSportLabel"], max: 80), candidatePhotoID: photoID))
        case "MatchActions":
            try SwipeJSON.keys(p, required: ["primary"])
            let primary = try button(p["primary"], styled: true)
            content = .actions(label: primary.0, style: primary.1)
        default: throw ScreenFailure.unsupported
        }
        let style = try ComponentPresentation.decode(value["presentation"], component: alias, onboarding: alias == "AuthStack", navigationSpacing: alias == "AuthNavigation")
        var children: [SwipeMatchNode] = []
        if container {
            for child in try SwipeJSON.array(value["components"], min: 1, max: item == "MatchScreen" ? 16 : 12) { children.append(try node(child, parent: item, depth: depth + 1)) }
        }
        return .init(id: id, content: content, presentation: style, children: children)
    }
    private func button(_ raw: Any?, styled: Bool) throws -> (String, ComponentPresentation) {
        let button = try SwipeJSON.object(raw)
        try SwipeJSON.keys(button, required: ["label", "action"], optional: styled ? ["presentation"] : [])
        let action = try SwipeJSON.object(button["action"])
        try SwipeJSON.keys(action, required: ["kind", "operation"])
        guard action["kind"] as? String == "native", action["operation"] as? String == "swipe.keepSwiping" else { throw ScreenFailure.unsupported }
        return try (SwipeJSON.string(button["label"], max: 80), ComponentPresentation.decode(button["presentation"], component: "Button"))
    }
}
