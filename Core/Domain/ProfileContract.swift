import Foundation

public enum ProfileMessage: String, CaseIterable, Sendable {
    case loading, loadFailed, saveFailed, saved, publishFailed, published, invalidInput, invalidRange
    case tooManyRanges, invalidTimeZone, conflict, retry, locationDenied, photoInvalid, photoUploadFailed
    case photoLimit, profileRequired, discardTitle, discardDetail, discard, keepEditing, entryLabel, saving, publishing
}
public struct ProfileChoice: Equatable, Sendable, Identifiable { public let id, label, detail: String }
public struct ProfilePhotoLabels: Equatable, Sendable {
    public let title, helper, main, extra, empty: String
    public let choose, replace, remove, makeMain: ProfileButton
}
public struct ProfileTimeZoneLabels: Equatable, Sendable {
    public let label, helper, search, confirm, cancel: String
    public let action: ProfileAction
}
public struct ProfileRangeEditor: Equatable, Sendable {
    public let day: Int
    public let from, to, nextDay, empty: String
    public let add, remove: ProfileButton
}
public struct ProfileRangeSegment: Equatable, Sendable, Identifiable {
    public let id: String
    public let startMinute, endMinute: Int
}
public struct ProfileNode: Equatable, Sendable, Identifiable {
    public enum Content: Equatable, Sendable {
        case screen, portable(PortableComponent)
        case navigation(closeLabel: String, action: ProfileAction)
        case completion(title: String, summary: String, detail: String, current: Int)
        case section(title: String, detail: String, action: ProfileAction)
        case input(binding: String, label: String, placeholder: String, helper: String, multiline: Bool)
        case photos(ProfilePhotoLabels)
        case choices(binding: String, title: String, helper: String, multiple: Bool, options: [ProfileChoice])
        case location(title: String, helper: String, radiusLabel: String, unit: String, use: ProfileButton)
        case day(day: Int, label: String, empty: String, add: String, edit: String, action: ProfileAction)
        case timeZone(ProfileTimeZoneLabels)
        case rangeBar(day: Int?, segments: [ProfileRangeSegment], labels: [String], accessibility: String)
        case rangeEditor(ProfileRangeEditor)
        case actions([ProfileButton])
    }
    public var containsAvailabilityDisclosure: Bool {
        if id == "availability.disclosure", case .portable(.text(let text, _)) = content {
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return children.contains { $0.containsAvailabilityDisclosure }
    }
    public let id: String
    public let content: Content
    public let presentation: ComponentPresentation
    public let children: [ProfileNode]
}
public struct ProfileSnapshot: Sendable {
    public let userID: UUID
    public let revision: Int
    public let onboardingCompleted, published, canSwipe: Bool
    public let nextSection: ProfileSection
    public let draft: ProfileDraft
    public let screens: [ProfileSection: ProfileNode]
    public let days: [Int: ProfileNode]
    public let messages: [ProfileMessage: String]

    public static func decode(_ data: Data, userID: UUID) throws -> Self {
        let p = try SwipeJSON.envelope(data, payload: "result", maximumBytes: 1_048_576)
        try SwipeJSON.keys(p, required: ["userId", "revision", "onboardingCompleted", "published", "canSwipe", "nextSection", "draft", "screens", "messages"])
        guard try SwipeJSON.uuid(p["userId"]) == userID else { throw ScreenFailure.unauthorized }
        let onboarding = try SwipeJSON.boolean(p["onboardingCompleted"])
        let published = try SwipeJSON.boolean(p["published"])
        let canSwipe = try SwipeJSON.boolean(p["canSwipe"])
        guard !canSwipe || (onboarding && published), let rawSection = p["nextSection"] as? String,
              let section = ProfileSection(rawValue: rawSection) else { throw ScreenFailure.invalidResponse }
        let rawScreens = try SwipeJSON.object(p["screens"])
        try SwipeJSON.keys(rawScreens, required: Set(ProfileSection.allCases.map(\.rawValue)).union(["days"]))
        var screens: [ProfileSection: ProfileNode] = [:]
        for section in ProfileSection.allCases {
            var parser = ProfileParser(section: section, day: nil)
            screens[section] = try parser.node(SwipeJSON.document(rawScreens[section.rawValue]), parent: nil, depth: 1)
        }
        var days: [Int: ProfileNode] = [:]
        for raw in try SwipeJSON.array(rawScreens["days"], min: 7, max: 7) {
            let wrapper = try SwipeJSON.object(raw)
            try SwipeJSON.keys(wrapper, required: ["day", "screen"])
            let day = try SwipeJSON.integer(wrapper["day"], range: 1...7)
            guard days[day] == nil else { throw ScreenFailure.invalidResponse }
            var parser = ProfileParser(section: .availability, day: day)
            days[day] = try parser.node(SwipeJSON.document(wrapper["screen"]), parent: nil, depth: 1)
        }
        let rawMessages = try SwipeJSON.object(p["messages"])
        try SwipeJSON.keys(rawMessages, required: Set(ProfileMessage.allCases.map(\.rawValue)))
        var messages: [ProfileMessage: String] = [:]
        for key in ProfileMessage.allCases { messages[key] = try SwipeJSON.string(rawMessages[key.rawValue], max: 240) }
        return try .init(userID: userID, revision: SwipeJSON.integer(p["revision"], range: 0...9_007_199_254_740_991), onboardingCompleted: onboarding, published: published, canSwipe: canSwipe, nextSection: section, draft: ProfileDraft.decode(p["draft"]), screens: screens, days: days, messages: messages)
    }
}

private struct ProfileParser {
    let section: ProfileSection
    let day: Int?
    var ids: Set<String> = []
    var singleton: Set<String> = []
    var bindings: Set<String> = []
    var dayRows: Set<Int> = []
    mutating func node(_ raw: Any, parent: String?, depth: Int) throws -> ProfileNode {
        guard depth <= 6, ids.count < 100 else { throw ScreenFailure.invalidResponse }
        let value = try SwipeJSON.object(raw)
        let item = try SwipeJSON.string(value["item"], max: 80)
        if PresentationRegistry.accepts(item, parent: parent) {
            let shared = try PresentationRegistry.decode(value)
            guard ids.insert(shared.id).inserted else { throw ScreenFailure.invalidResponse }
            var children: [ProfileNode] = []
            for child in shared.children { children.append(try node(child, parent: "Stack", depth: depth + 1)) }
            return .init(id: shared.id, content: .portable(shared.component), presentation: shared.style, children: children)
        }
        guard parent == nil ? item == "ProfileScreen" : ["ProfileScreen", "Stack", "AuthStack"].contains(parent!),
              item != "ProfileScreen" || parent == nil else { throw ScreenFailure.unsupported }
        let root = item == "ProfileScreen"
        try SwipeJSON.keys(value, required: root ? ["item", "id", "version", "parameters", "components"] : ["item", "id", "version", "parameters"], optional: ["presentation"])
        let id = try SwipeJSON.identifier(value["id"])
        guard ids.insert(id).inserted else { throw ScreenFailure.invalidResponse }
        _ = try SwipeJSON.integer(value["version"], range: 1...1)
        let p = try SwipeJSON.object(value["parameters"])
        var alias = "AuthStack"
        var navigationSpacing = false
        let content: ProfileNode.Content
        switch item {
        case "ProfileScreen":
            try SwipeJSON.keys(p, required: ["section", "requiredNativeState"])
            guard p["section"] as? String == section.rawValue, p["requiredNativeState"] as? String == "sessionVerified" else { throw ScreenFailure.invalidResponse }
            content = .screen; alias = "AuthScreen"
        case "ProfileNavigation":
            guard parent == "ProfileScreen", singleton.insert(item).inserted else { throw ScreenFailure.invalidResponse }
            try SwipeJSON.keys(p, required: ["brand", "closeLabel", "action"])
            let action = try action(p["action"])
            guard p["brand"] as? String == "SCOUT", action == .close || action == .back else { throw ScreenFailure.unsupported }
            content = try .navigation(closeLabel: text(p, "closeLabel", 80), action: action)
            alias = "AuthNavigation"; navigationSpacing = true
        case "ProfileCompletion":
            try SwipeJSON.keys(p, required: ["title", "summary", "detail", "current", "total"])
            _ = try SwipeJSON.integer(p["total"], range: 3...3)
            content = try .completion(title: text(p, "title", 80), summary: text(p, "summary", 80), detail: text(p, "detail", 240), current: SwipeJSON.integer(p["current"], range: 0...3))
        case "ProfileSectionRow":
            try SwipeJSON.keys(p, required: ["title", "detail", "action"])
            let action = try action(p["action"])
            guard case .editSection = action else { throw ScreenFailure.unsupported }
            content = try .section(title: text(p, "title", 80), detail: text(p, "detail", 240), action: action)
        case "ProfileTextInput":
            try SwipeJSON.keys(p, required: ["binding", "label", "placeholder", "helper", "multiline"])
            let binding = try text(p, "binding", 80)
            guard ["firstName", "age", "bio"].contains(binding), bindings.insert(binding).inserted,
                  binding == "bio" ? section == .photosBio : section == .basics, day == nil else { throw ScreenFailure.invalidResponse }
            let multiline = try SwipeJSON.boolean(p["multiline"])
            guard multiline == (binding == "bio") else { throw ScreenFailure.invalidResponse }
            content = try .input(binding: binding, label: text(p, "label", 80), placeholder: text(p, "placeholder", 200, empty: true), helper: text(p, "helper", 240, empty: true), multiline: multiline)
            alias = "AuthForm"
        case "ProfilePhotoManager":
            guard section == .photosBio, day == nil, singleton.insert(item).inserted else { throw ScreenFailure.invalidResponse }
            try SwipeJSON.keys(p, required: ["binding", "title", "helper", "mainLabel", "extraLabel", "emptyLabel", "choose", "replace", "remove", "makeMain"])
            guard p["binding"] as? String == "photos" else { throw ScreenFailure.unsupported }
            content = try .photos(.init(title: text(p, "title", 80), helper: text(p, "helper", 240), main: text(p, "mainLabel", 80), extra: text(p, "extraLabel", 80), empty: text(p, "emptyLabel", 80), choose: button(p["choose"], equals: .choosePhoto), replace: button(p["replace"], equals: .replacePhoto), remove: button(p["remove"], equals: .removePhoto), makeMain: button(p["makeMain"], equals: .makeMain)))
        case "ProfileChoiceGroup":
            try SwipeJSON.keys(p, required: ["binding", "title", "helper", "multiple", "options"])
            let binding = try text(p, "binding", 80)
            let multiple = try SwipeJSON.boolean(p["multiple"])
            let approved: [String]
            switch binding {
            case "skill": approved = ProfileSkill.allCases.map(\.rawValue)
            case "intensity": approved = ProfileIntensity.allCases.map(\.rawValue)
            case "intents": approved = ProfileIntent.allCases.map(\.rawValue)
            case "sportId": approved = ["pickleball"]
            default: throw ScreenFailure.unsupported
            }
            guard day == nil, bindings.insert(binding).inserted, multiple == (binding == "intents"),
                  binding == "sportId" ? section == .basics : section == .game else { throw ScreenFailure.invalidResponse }
            let options = try SwipeJSON.array(p["options"], min: 1, max: 4).map { raw -> ProfileChoice in
                let o = try SwipeJSON.object(raw); try SwipeJSON.keys(o, required: ["id", "label", "detail"])
                return try .init(id: text(o, "id", 80), label: text(o, "label", 80), detail: text(o, "detail", 240, empty: true))
            }
            guard Set(options.map(\.id)).count == options.count, Set(options.map(\.id)).isSubset(of: Set(approved)) else { throw ScreenFailure.invalidResponse }
            content = try .choices(binding: binding, title: text(p, "title", 80), helper: text(p, "helper", 240, empty: true), multiple: multiple, options: options)
        case "ProfileLocation":
            guard section == .location, day == nil, singleton.insert(item).inserted else { throw ScreenFailure.invalidResponse }
            try SwipeJSON.keys(p, required: ["binding", "title", "helper", "radiusLabel", "unitLabel", "minimumMiles", "maximumMiles", "useLocation"])
            guard p["binding"] as? String == "location", p["unitLabel"] as? String == "mi" else { throw ScreenFailure.unsupported }
            _ = try SwipeJSON.integer(p["minimumMiles"], range: 1...1); _ = try SwipeJSON.integer(p["maximumMiles"], range: 62...62)
            content = try .location(title: text(p, "title", 80), helper: text(p, "helper", 240), radiusLabel: text(p, "radiusLabel", 80), unit: text(p, "unitLabel", 80), use: button(p["useLocation"], equals: .useLocation))
        case "AvailabilityDayRow":
            try SwipeJSON.keys(p, required: ["binding", "label", "emptySummary", "addLabel", "editLabel", "action"])
            let bound = try boundDay(p["binding"])
            guard day == nil, dayRows.insert(bound).inserted else { throw ScreenFailure.invalidResponse }
            let action = try action(p["action"])
            guard action == .editDay(bound) else { throw ScreenFailure.invalidResponse }
            content = try .day(day: bound, label: text(p, "label", 80), empty: text(p, "emptySummary", 240), add: text(p, "addLabel", 80), edit: text(p, "editLabel", 80), action: action)
        case "AvailabilityTimeZone":
            guard section == .availability, day == nil, singleton.insert(item).inserted else { throw ScreenFailure.invalidResponse }
            try SwipeJSON.keys(p, required: ["label", "helper", "searchLabel", "confirmLabel", "cancelLabel", "action"])
            let action = try action(p["action"])
            guard action == .chooseTimeZone else { throw ScreenFailure.unsupported }
            content = try .timeZone(.init(label: text(p, "label", 80), helper: text(p, "helper", 240), search: text(p, "searchLabel", 80), confirm: text(p, "confirmLabel", 80), cancel: text(p, "cancelLabel", 80), action: action))
        case "AvailabilityRangeBar":
            let hasBinding = p["binding"] != nil
            try SwipeJSON.keys(p, required: ["scaleLabels", "accessibilityLabel", hasBinding ? "binding" : "segments"])
            let bound = hasBinding ? try boundDay(p["binding"]) : nil
            if let bound { guard day == bound else { throw ScreenFailure.invalidResponse } }
            let segments: [ProfileRangeSegment] = hasBinding ? [] : try SwipeJSON.array(p["segments"], min: 0, max: 8).map { raw in
                let s = try SwipeJSON.object(raw); try SwipeJSON.keys(s, required: ["id", "startMinute", "endMinute"])
                let start = try SwipeJSON.integer(s["startMinute"], range: 0...1439)
                let end = try SwipeJSON.integer(s["endMinute"], range: 1...1440)
                guard start < end else { throw ScreenFailure.invalidResponse }
                return try .init(id: SwipeJSON.identifier(s["id"]), startMinute: start, endMinute: end)
            }
            guard Set(segments.map(\.id)).count == segments.count else { throw ScreenFailure.invalidResponse }
            let labels = try SwipeJSON.array(p["scaleLabels"], min: 5, max: 5).map { try SwipeJSON.string($0, max: 80) }
            content = try .rangeBar(day: bound, segments: segments, labels: labels, accessibility: text(p, "accessibilityLabel", 240))
        case "AvailabilityRangeEditor":
            try SwipeJSON.keys(p, required: ["binding", "fromLabel", "toLabel", "nextDayLabel", "emptyLabel", "add", "remove"])
            let bound = try boundDay(p["binding"])
            guard day == bound, singleton.insert(item).inserted else { throw ScreenFailure.invalidResponse }
            content = try .rangeEditor(.init(day: bound, from: text(p, "fromLabel", 80), to: text(p, "toLabel", 80), nextDay: text(p, "nextDayLabel", 80), empty: text(p, "emptyLabel", 240), add: button(p["add"], equals: .addRange(bound)), remove: button(p["remove"], equals: .removeRange(bound))))
        case "ProfileActions":
            try SwipeJSON.keys(p, required: ["buttons"])
            content = .actions(try SwipeJSON.array(p["buttons"], min: 1, max: 3).map { try button($0) }); alias = "AuthActions"
        default: throw ScreenFailure.unsupported
        }
        var children: [ProfileNode] = []
        if root { for child in try SwipeJSON.array(value["components"], min: 1, max: 16) { children.append(try node(child, parent: item, depth: depth + 1)) } }
        return try .init(id: id, content: content, presentation: ComponentPresentation.decode(value["presentation"], component: alias, onboarding: alias == "AuthStack", navigationSpacing: navigationSpacing), children: children)
    }
    private func text(_ p: [String: Any], _ key: String, _ max: Int, empty: Bool = false) throws -> String {
        if empty, let s = p[key] as? String, s.isEmpty { return s }
        return try SwipeJSON.string(p[key], max: max)
    }
    private func boundDay(_ raw: Any?) throws -> Int {
        guard section == .availability else { throw ScreenFailure.invalidResponse }
        let p = try SwipeJSON.object(raw); try SwipeJSON.keys(p, required: ["kind", "day"])
        guard p["kind"] as? String == "draftDay" else { throw ScreenFailure.unsupported }
        return try SwipeJSON.integer(p["day"], range: 1...7)
    }
    private func action(_ raw: Any?) throws -> ProfileAction {
        let result = try ProfileAction.decode(raw); try result.validate(section: section, day: day); return result
    }
    private func button(_ raw: Any?, equals expected: ProfileAction? = nil) throws -> ProfileButton {
        let result = try ProfileButton.decode(raw); try result.action.validate(section: section, day: day)
        if let expected { guard result.action == expected else { throw ScreenFailure.unsupported } }
        return result
    }
}

public struct ProfileRadiusChange: Encodable, Equatable, Sendable {
    public let idempotencyKey: String
    public let expectedRevision: Int
    public let radiusMiles: Int
    public init(expectedRevision: Int, radiusMiles: Int) {
        self.idempotencyKey = UUID().uuidString.lowercased()
        self.expectedRevision = expectedRevision
        self.radiusMiles = radiusMiles
    }
}

public protocol ProfileProviding: Sendable {
    func saveRadius(_ change: ProfileRadiusChange, userID: UUID) async throws -> ProfileSnapshot
    func load(userID: UUID) async throws -> ProfileSnapshot
    func submit(_ body: Data, userID: UUID, disclosedAvailability: Bool) async throws -> ProfileSnapshot
    func upload(_ jpeg: Data, replacing: UUID?, revision: Int, idempotencyKey: UUID, userID: UUID) async throws -> ProfileSnapshot
    func photo(_ photoID: UUID, userID: UUID) async throws -> Data
}
public struct ProfileServiceError: Error, Equatable, Sendable {
    public let code, message: String
    public let retryable: Bool
    public let fieldErrors: [String: String]
    public static func decode(_ data: Data) throws -> Self {
        let p = try SwipeJSON.envelope(data, payload: "error")
        try SwipeJSON.keys(p, required: ["code", "message", "retryable", "fieldErrors"])
        let code = try SwipeJSON.string(p["code"], max: 80)
        guard ["invalid_input", "onboarding_required", "profile_required", "revision_conflict", "idempotency_conflict", "photo_not_found", "photo_limit", "storage_unavailable", "unsupported_capability", "unauthenticated", "forbidden", "provider_unavailable"].contains(code) else { throw ScreenFailure.unsupported }
        let fields = try SwipeJSON.object(p["fieldErrors"])
        guard Set(fields.keys).isSubset(of: ["firstName", "age", "sportId", "photoIds", "bio", "skill", "intensity", "intents", "location", "availability"]) else { throw ScreenFailure.invalidResponse }
        var errors: [String: String] = [:]
        for (key, value) in fields { errors[key] = try SwipeJSON.string(value, max: 240) }
        return try .init(code: code, message: SwipeJSON.string(p["message"], max: 240), retryable: SwipeJSON.boolean(p["retryable"]), fieldErrors: errors)
    }
}
