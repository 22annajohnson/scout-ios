import Foundation

/// One installed vocabulary for data-only components. Page names do not select this list.
public enum PresentationRegistry {
    public static let profile = "presentation-tree-v1"
    public static let names: Set<String> = ["Text", "Stack", "AuthStack", "AuthIntroduction", "AuthNotice", "AuthProgress", "StatGrid", "IconRows", "ProfileIdentity", "MatchVibe"]
    private static let bodyContainers: Set<String> = ["AuthScreen", "OnboardingScreen", "SwipeCard", "MatchScreen", "MatchInbox", "ProfileScreen", "Stack", "AuthStack"]
    static func accepts(_ item: String, parent: String?) -> Bool {
        parent.map { bodyContainers.contains($0) && names.contains(item) } ?? false
    }
    static func decode(_ node: [String: Any]) throws -> (id: String, component: PortableComponent, style: ComponentPresentation, children: [Any]) {
        let item = try SwipeJSON.string(node["item"], max: 80)
        let stack = item == "Stack" || item == "AuthStack"
        try SwipeJSON.keys(node, required: stack ? ["item", "id", "version", "parameters", "components"] : ["item", "id", "version", "parameters"], optional: ["presentation"])
        _ = try SwipeJSON.integer(node["version"], range: 1...1)
        let id = try SwipeJSON.identifier(node["id"])
        let p = try SwipeJSON.object(node["parameters"])
        let content: PortableComponent
        var alias = "AuthIntroduction"
        switch item {
        case "Stack", "AuthStack":
            try SwipeJSON.keys(p, required: ["spacing"], optional: ["leadingIcon"])
            guard let key = p["spacing"] as? String, let spacing = ["compact": 8, "regular": 16, "spacious": 24][key] else { throw ScreenFailure.unsupported }
            guard p["leadingIcon"] == nil || p["leadingIcon"] as? String == "play" else { throw ScreenFailure.unsupported }
            content = .stack(spacing, leadingPlay: p["leadingIcon"] != nil); alias = "AuthStack"
        case "Text":
            try SwipeJSON.keys(p, required: ["text", "role"])
            let role = try SwipeJSON.string(p["role"], max: 80)
            guard ["headline", "body", "label", "caption", "display"].contains(role) else { throw ScreenFailure.unsupported }
            content = try .text(SwipeJSON.string(p["text"], max: 500), role: role)
        case "AuthIntroduction":
            try SwipeJSON.keys(p, required: ["eyebrow", "title", "detail"])
            guard let eyebrow = p["eyebrow"] as? String, eyebrow.unicodeScalars.count <= 80 else { throw ScreenFailure.invalidResponse }
            content = try .introduction(eyebrow: eyebrow, title: SwipeJSON.string(p["title"], max: 120), detail: SwipeJSON.string(p["detail"], max: 240))
        case "AuthNotice":
            try SwipeJSON.keys(p, required: ["title", "detail", "tone"])
            guard let raw = p["tone"] as? String, let tone = NoticeTone(rawValue: raw) else { throw ScreenFailure.unsupported }
            content = try .notice(title: SwipeJSON.string(p["title"], max: 120), detail: SwipeJSON.string(p["detail"], max: 240), tone: tone); alias = "AuthNotice"
        case "AuthProgress":
            try SwipeJSON.keys(p, required: ["label", "accessibilityLabel", "current", "total"])
            let total = try SwipeJSON.integer(p["total"], range: 1...12)
            content = try .progress(label: SwipeJSON.string(p["label"], max: 120), accessibility: SwipeJSON.string(p["accessibilityLabel"], max: 240), current: SwipeJSON.integer(p["current"], range: 0...total), total: total); alias = "AuthProgress"
        case "ProfileIdentity":
            try SwipeJSON.keys(p, required: ["name", "age", "sportLabel"], optional: ["introduction", "levelLabel"])
            content = try .identity(.init(name: SwipeJSON.string(p["name"], max: 80), age: SwipeJSON.integer(p["age"], range: 18...150), introduction: SwipeJSON.optionalString(p["introduction"], max: 240), sportLabel: SwipeJSON.string(p["sportLabel"], max: 80), levelLabel: SwipeJSON.optionalString(p["levelLabel"], max: 80)))
        case "MatchVibe":
            try SwipeJSON.keys(p, required: ["eyebrow", "title", "detail", "traits"], optional: ["traitsHeading", "basis"])
            let traits = try SwipeJSON.array(p["traits"], min: 0, max: 3).map { raw -> SwipeTrait in
                let t = try SwipeJSON.object(raw); try SwipeJSON.keys(t, required: ["label", "descriptor", "value", "accent"])
                let accent = try SwipeJSON.string(t["accent"], max: 80)
                guard ["mint", "blue", "violet"].contains(accent) else { throw ScreenFailure.unsupported }
                return try .init(label: SwipeJSON.string(t["label"], max: 80), descriptor: SwipeJSON.string(t["descriptor"], max: 80), value: SwipeJSON.number(t["value"], range: 0...5), accent: accent)
            }
            guard Set(traits.map(\.label)).count == traits.count else { throw ScreenFailure.invalidResponse }
            content = try .vibe(.init(eyebrow: SwipeJSON.string(p["eyebrow"], max: 80), title: SwipeJSON.string(p["title"], max: 80), detail: SwipeJSON.string(p["detail"], max: 240), traitsHeading: SwipeJSON.optionalString(p["traitsHeading"], max: 80), basis: SwipeJSON.optionalString(p["basis"], max: 240), traits: traits))
        case "StatGrid":
            try SwipeJSON.keys(p, required: ["columns", "items"]); _ = try SwipeJSON.integer(p["columns"], range: 3...3)
            let items = try SwipeJSON.array(p["items"], min: 1, max: 3).map { raw -> SwipeStat in
                let v = try SwipeJSON.object(raw); try SwipeJSON.keys(v, required: ["id", "label", "value"])
                return try .init(id: SwipeJSON.identifier(v["id"]), label: SwipeJSON.string(v["label"], max: 80), value: SwipeJSON.string(v["value"], max: 80))
            }
            guard Set(items.map(\.id)).count == items.count else { throw ScreenFailure.invalidResponse }
            content = .stats(items); alias = "ProfileDetails"
        case "IconRows":
            try SwipeJSON.keys(p, required: ["rows"])
            let rows = try SwipeJSON.array(p["rows"], min: 1, max: 3).map { raw -> SwipeIconRow in
                let v = try SwipeJSON.object(raw); try SwipeJSON.keys(v, required: ["id", "icon", "title", "detail"])
                guard v["icon"] as? String == "shield" else { throw ScreenFailure.unsupported }
                return try .init(id: SwipeJSON.identifier(v["id"]), title: SwipeJSON.string(v["title"], max: 80), detail: SwipeJSON.string(v["detail"], max: 240))
            }
            guard Set(rows.map(\.id)).count == rows.count else { throw ScreenFailure.invalidResponse }
            content = .iconRows(rows); alias = "ProfileDetails"
        default: throw ScreenFailure.unsupported
        }
        return try (id, content, ComponentPresentation.decode(node["presentation"], component: alias, onboarding: stack), stack ? SwipeJSON.array(node["components"], min: 1, max: 12) : [])
    }
}
public enum PortableComponent: Equatable, Sendable {
    case stack(Int, leadingPlay: Bool), text(String, role: String)
    case introduction(eyebrow: String, title: String, detail: String)
    case notice(title: String, detail: String, tone: NoticeTone)
    case progress(label: String, accessibility: String, current: Int, total: Int)
    case identity(SwipeIdentity), vibe(SwipeVibe), stats([SwipeStat]), iconRows([SwipeIconRow])
}
