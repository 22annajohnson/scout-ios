import Foundation
import CoreFoundation

public enum ScreenFailure: Error, Equatable, Sendable {
    case unavailable, unsupported, invalidResponse, configuration, unauthorized
}

public enum NativeAuthOperation: String, Decodable, Sendable {
    case signIn = "auth.signIn"
}

public enum AuthDestination: String, Decodable, Sendable {
    case createAccount = "auth.createAccount", forgotPassword = "auth.forgotPassword"
}

public enum ScreenAction: Equatable, Sendable {
    case native(NativeAuthOperation)
    case navigate(AuthDestination)
}

public struct ScreenButton: Equatable, Sendable {
    public let label: String
    public let action: ScreenAction
}

public enum AuthField: String, Sendable { case email, password, passwordConfirmation }

public struct ScreenNode: Identifiable, Equatable, Sendable {
    public let id: String
    public let content: Content
    public let children: [ScreenNode]
    public enum Content: Equatable, Sendable {
        case authScreen(screenID: String)
        case navigation(brand: String, back: Bool)
        case introduction(eyebrow: String, title: String, detail: String)
        case authForm(mode: String, secondary: ScreenButton?)
        case authField(field: AuthField, label: String, placeholder: String, helper: String)
        case actions(primary: ScreenButton, secondary: ScreenButton?)
    }
}

public struct ScreenDocument: Equatable, Sendable {
    public let requestID: String
    public let root: ScreenNode

    /// Validate before constructing renderable values. No arbitrary parameters reach views/actions.
    public static func decode(_ data: Data) throws -> ScreenDocument {
        guard data.count <= 65_536,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ScreenFailure.invalidResponse
        }
        try keys(object, required: ["version", "requestId", "template", "components"])
        guard integer(object["version"]) == 1 else { throw ScreenFailure.unsupported }
        let requestID = try string(object, "requestId", max: 80)
        guard let template = object["template"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
        try keys(template, required: ["id", "revision"])
        guard try string(template, "id") == "auth_login", integer(template["revision"]) == 1 else {
            throw ScreenFailure.unsupported
        }
        guard let roots = object["components"] as? [[String: Any]], roots.count == 1 else {
            throw ScreenFailure.invalidResponse
        }
        var ids = Set<String>()
        let root = try decodeNode(roots[0], depth: 0, ids: &ids)
        guard case .authScreen("login") = root.content else { throw ScreenFailure.invalidResponse }
        return ScreenDocument(requestID: requestID, root: root)
    }

    private static func decodeNode(_ node: [String: Any], depth: Int, ids: inout Set<String>) throws -> ScreenNode {
        guard depth <= 6, ids.count < 100 else { throw ScreenFailure.invalidResponse }
        let item = try string(node, "item")
        let container = item == "AuthScreen" || item == "AuthForm"
        try keys(node, required: container ? ["item", "id", "version", "parameters", "components"] : ["item", "id", "version", "parameters"])
        let id = try string(node, "id", max: 80)
        guard id.range(of: "^[a-z][a-zA-Z0-9_.-]{0,79}$", options: .regularExpression) != nil, ids.insert(id).inserted else { throw ScreenFailure.invalidResponse }
        guard integer(node["version"]) == 1 else { throw ScreenFailure.unsupported }
        guard let p = node["parameters"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
        let rawChildren: [[String: Any]]
        if container {
            guard let values = node["components"] as? [[String: Any]] else { throw ScreenFailure.invalidResponse }
            rawChildren = values
        } else { rawChildren = [] }
        let children = try rawChildren.map { try decodeNode($0, depth: depth + 1, ids: &ids) }
        let content: ScreenNode.Content
        switch try string(node, "item") {
        case "AuthScreen":
            try keys(p, required: ["screenId"])
            guard children.count == 4,
                  case .navigation = children[0].content, case .introduction = children[1].content,
                  case .authForm = children[2].content, case .actions = children[3].content else {
                throw ScreenFailure.invalidResponse
            }
            content = .authScreen(screenID: try string(p, "screenId"))
        case "AuthNavigation":
            try keys(p, required: ["brand", "back"])
            guard let backNumber = p["back"] as? NSNumber, CFGetTypeID(backNumber) == CFBooleanGetTypeID(), !backNumber.boolValue, try string(p, "brand") == "SCOUT" else { throw ScreenFailure.invalidResponse }
            content = .navigation(brand: try string(p, "brand"), back: false)
        case "AuthIntroduction":
            try keys(p, required: ["eyebrow", "title", "detail"])
            content = .introduction(eyebrow: try string(p, "eyebrow", max: 80), title: try string(p, "title", max: 120), detail: try string(p, "detail", max: 240))
        case "AuthForm":
            try keys(p, required: ["mode", "secondary"])
            guard try string(p, "mode") == "signIn", children.count == 2,
                  case .authField(.email, _, _, _) = children[0].content,
                  case .authField(.password, _, _, _) = children[1].content else { throw ScreenFailure.invalidResponse }
            content = .authForm(mode: "signIn", secondary: try optionalButton(p["secondary"]))
        case "AuthField":
            try keys(p, required: ["field", "label", "placeholder", "helper"])
            guard let field = AuthField(rawValue: try string(p, "field")) else { throw ScreenFailure.unsupported }
            content = .authField(field: field, label: try string(p, "label", max: 80), placeholder: try string(p, "placeholder", max: 80), helper: try string(p, "helper", max: 240))
        case "AuthActions":
            try keys(p, required: ["primary", "secondary"])
            guard let primary = try optionalButton(p["primary"]) else { throw ScreenFailure.invalidResponse }
            content = .actions(primary: primary, secondary: try optionalButton(p["secondary"]))
        default: throw ScreenFailure.unsupported
        }
        switch content {
        case .authScreen, .authForm: break
        default: guard children.isEmpty else { throw ScreenFailure.invalidResponse }
        }
        return ScreenNode(id: id, content: content, children: children)
    }

    private static func optionalButton(_ value: Any?) throws -> ScreenButton? {
        guard let value else { return nil }
        guard let button = value as? [String: Any], let action = button["action"] as? [String: Any] else {
            throw ScreenFailure.invalidResponse
        }
        try keys(button, required: ["label", "action"])
        let intent: ScreenAction
        switch try string(action, "kind") {
        case "native":
            try keys(action, required: ["kind", "operation"])
            guard let operation = NativeAuthOperation(rawValue: try string(action, "operation")) else { throw ScreenFailure.unsupported }
            intent = .native(operation)
        case "navigate":
            try keys(action, required: ["kind", "destination"])
            guard let destination = AuthDestination(rawValue: try string(action, "destination")) else { throw ScreenFailure.unsupported }
            intent = .navigate(destination)
        default: throw ScreenFailure.unsupported
        }
        return ScreenButton(label: try string(button, "label", max: 80), action: intent)
    }

    private static func string(_ object: [String: Any], _ key: String, max: Int = 2_000) throws -> String {
        guard let value = object[key] as? String, !value.isEmpty, value.count <= max else { throw ScreenFailure.invalidResponse }
        return value
    }
    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue == Double(number.intValue) else { return nil }
        return number.intValue
    }
    private static func keys(_ object: [String: Any], required: Set<String>, optional: Set<String> = []) throws {
        let actual = Set(object.keys)
        guard required.isSubset(of: actual), actual.isSubset(of: required.union(optional)) else {
            throw ScreenFailure.invalidResponse
        }
    }
}

public protocol ScreenProviding: Sendable {
    func loginScreen() async throws -> ScreenDocument
}
