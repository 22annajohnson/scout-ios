import Foundation
import CoreFoundation

public enum ScreenFailure: Error, Equatable, Sendable {
    case unavailable, unsupported, invalidResponse, configuration, unauthorized
}
public enum ScreenCapability: String, Sendable {
    case legacyAuth = "auth-v1"
    case composition = "auth-composition-v1"
    case styledComposition = "auth-composition-v2"
    case authFlow = "auth-flow-v1"
    case authMessages = "auth-flow-v2"
    case recovery = "auth-recovery-v1"
    case onboarding = "onboarding-v1"
    case onboardingPresentation = "onboarding-v2"
    var supportsOnboarding: Bool { self == .onboarding || self == .onboardingPresentation }
    public var supportsAuthFlow: Bool { self == .authFlow || self == .authMessages || self == .recovery }
    var supportsPresentation: Bool { supportsOnboarding || self == .styledComposition || supportsAuthFlow }
}
public enum NativeScreenState: String, Sendable { case `public`, sessionVerified, confirmationPending, resetRequested, passwordRecovery, passwordUpdated, recoveryExpired }
public enum NativeAuthOperation: String, Decodable, Sendable { case signOut = "auth.signOut", signIn = "auth.signIn", signUp = "auth.signUp", resendConfirmation = "auth.resendConfirmation", sendPasswordReset = "auth.sendPasswordReset", updatePassword = "auth.updatePassword" }
public enum AuthDestination: String, Decodable, Sendable {
    case login = "auth.login", createAccount = "auth.createAccount", forgotPassword = "auth.forgotPassword"
}
public enum ScreenAction: Equatable, Sendable {
    case native(NativeAuthOperation)
    case navigate(AuthDestination)
    case submit(OnboardingOperation)
    case device(OnboardingDeviceOperation)
}
public struct ScreenButton: Equatable, Sendable {
    public let label: String
    public let action: ScreenAction
    public let presentation: ComponentPresentation
}
public enum AuthField: String, Sendable { case email, password, passwordConfirmation }
public enum ActionPlacement: String, Sendable { case inline, footer }
public enum StackSpacing: String, Sendable { case compact, regular }
public enum NoticeTone: String, Sendable { case info, success }
public struct ScreenNode: Identifiable, Equatable, Sendable {
    public let id: String
    public let content: Content
    public let children: [ScreenNode]
    public let presentation: ComponentPresentation
    public var isFooter: Bool {
        if case .actions(_, _, .footer) = content { return true }
        return false
    }
    public enum Content: Equatable, Sendable {
        case portable(PortableComponent)
        case authScreen(screenID: String, requiredState: NativeScreenState)
        case onboardingNavigation(back: Bool, caption: String)
        case navigationHeader(brandSize: String, caption: String, backLabel: String?, action: ScreenAction?)
        case profileForm
        case profileField(field: ProfileField, label: String, placeholder: String, helper: String)
        case choice(value: String, title: String, detail: String, status: String, selected: Bool, available: Bool)
        case photoStarter(title: String, detail: String, available: Bool)
        case text(text: String, role: String)
        case stack(spacing: StackSpacing)
        case progress(label: String, accessibilityLabel: String, current: Int, total: Int)
        case navigation(brand: String, back: Bool)
        case introduction(eyebrow: String, title: String, detail: String)
        case legal(detail: String, termsLabel: String, privacyLabel: String)
        case notice(title: String, detail: String, tone: NoticeTone)
        case authForm(mode: String, secondary: ScreenButton?)
        case authField(field: AuthField, label: String, placeholder: String, helper: String)
        case actions(primary: ScreenButton, secondary: ScreenButton?, placement: ActionPlacement)
    }
}
public struct ScreenDocument: Equatable, Sendable {
    public let requestID: String
    public let authMessages: [AuthMessageKey: String]
    public var onboardingMessages: [OnboardingMessageKey: String] = [:]
    public let root: ScreenNode
    public var requiresVerifiedSession: Bool {
        if case .authScreen(_, .sessionVerified) = root.content { return true }
        return false
    }
    public func permitsRendering(sessionVerified: Bool, confirmationPending: Bool = false, recoveryState: RecoveryState = .none) -> Bool {
        guard case let .authScreen(_, state) = root.content else { return false }
        switch state {
        case .public: return true
        case .sessionVerified: return sessionVerified
        case .confirmationPending: return confirmationPending && !sessionVerified
        case .resetRequested: return recoveryState == .resetRequested && !sessionVerified
        case .passwordRecovery: return recoveryState == .passwordRecovery && !sessionVerified
        case .passwordUpdated: return recoveryState == .passwordUpdated && !sessionVerified
        case .recoveryExpired: return recoveryState == .recoveryExpired && !sessionVerified
        }
    }

    /// The negotiated capability selects validation; template names never select native layouts.
    public static func decode(_ data: Data, capability: ScreenCapability = .legacyAuth, portable: Bool = false) throws -> ScreenDocument {
        guard data.count <= 65_536,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ScreenFailure.invalidResponse }
        try keys(object, required: ["version", "requestId", "template", "components"])
        guard integer(object["version"]) == 1 else { throw ScreenFailure.unsupported }
        let requestID = try string(object, "requestId", max: 80)
        guard let template = object["template"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
        try keys(template, required: ["id", "revision"])
        _ = try identifier(template, "id")
        guard let revision = integer(template["revision"]), revision > 0, revision <= 2_147_483_647 else { throw ScreenFailure.unsupported }
        guard let roots = object["components"] as? [[String: Any]], roots.count == 1 else { throw ScreenFailure.invalidResponse }
        var ids = Set<String>()
        var forms = 0
        let root = try decodeNode(roots[0], parent: nil, depth: 1, capability: capability, portable: portable, ids: &ids, forms: &forms)
        guard case .authScreen = root.content else { throw ScreenFailure.invalidResponse }
        func emitsSignIn(_ node: ScreenNode) -> Bool {
            let buttons: [ScreenButton]
            switch node.content {
            case let .actions(primary, secondary, _): buttons = [primary] + [secondary].compactMap { $0 }
            case let .authForm(_, secondary): buttons = [secondary].compactMap { $0 }
            default: buttons = []
            }
            return buttons.contains { $0.action == .native(.signIn) } || node.children.contains(where: emitsSignIn)
        }
        guard !emitsSignIn(root) || forms == 1 else { throw ScreenFailure.invalidResponse }
        if capability.supportsAuthFlow {
            func flatten(_ node: ScreenNode) -> [ScreenNode] { [node] + node.children.flatMap(flatten) }
            let nodes = flatten(root)
            let modes = nodes.compactMap { node -> String? in
                if case let .authForm(mode, _) = node.content { return mode }; return nil
            }
            let legalCount = nodes.filter { if case .legal = $0.content { return true }; return false }.count
            guard case let .authScreen(_, state) = root.content, legalCount <= 1 else { throw ScreenFailure.invalidResponse }
            if !modes.isEmpty && state != .public && !(capability == .recovery && modes == ["updatePassword"] && state == .passwordRecovery) { throw ScreenFailure.invalidResponse }
            if modes == ["updatePassword"] && state != .passwordRecovery { throw ScreenFailure.invalidResponse }
            if modes.contains("signUp") && legalCount != 1 { throw ScreenFailure.invalidResponse }
            for node in nodes {
                let buttons: [ScreenButton]
                switch node.content {
                case let .actions(primary, secondary, _): buttons = [primary] + [secondary].compactMap { $0 }
                case let .authForm(_, secondary): buttons = [secondary].compactMap { $0 }
                default: buttons = []
                }
                for button in buttons {
                    switch button.action {
                    case .native(.signIn): guard modes == ["signIn"], state == .public else { throw ScreenFailure.invalidResponse }
                    case .native(.signUp): guard modes == ["signUp"], state == .public, legalCount == 1 else { throw ScreenFailure.invalidResponse }
                    case .native(.sendPasswordReset):
                        guard capability == .recovery, (modes == ["passwordReset"] && state == .public) || (modes.isEmpty && state == .resetRequested) else { throw ScreenFailure.invalidResponse }
                    case .native(.updatePassword):
                        guard capability == .recovery, modes == ["updatePassword"], state == .passwordRecovery else { throw ScreenFailure.invalidResponse }
                    case .native(.resendConfirmation): guard state == .confirmationPending, modes.isEmpty else { throw ScreenFailure.invalidResponse }
                    default: break
                    }
                }
            }
        }
        var messages: [AuthMessageKey: String] = [:]
        if capability == .authMessages || capability == .recovery {
            let messageKeys = capability == .recovery ? AuthMessageKey.recoveryKeys : AuthMessageKey.authFlowKeys
            guard let parameters = roots[0]["parameters"] as? [String: Any],
                  let catalog = parameters["messages"] as? [String: Any],
                  Set(catalog.keys) == Set(messageKeys.map(\.rawValue)) else { throw ScreenFailure.invalidResponse }
            for key in messageKeys {
                guard let value = catalog[key.rawValue] as? String,
                      (1...240).contains(value.unicodeScalars.count) else { throw ScreenFailure.invalidResponse }
                messages[key] = value
            }
        }
        var onboardingMessages: [OnboardingMessageKey: String] = [:]
        if capability == .onboardingPresentation {
            guard let parameters = roots[0]["parameters"] as? [String: Any],
                  let catalog = parameters["messages"] as? [String: Any],
                  Set(catalog.keys) == Set(OnboardingMessageKey.allCases.map(\.rawValue)) else { throw ScreenFailure.invalidResponse }
            for key in OnboardingMessageKey.allCases {
                onboardingMessages[key] = try string(catalog, key.rawValue, max: 240)
            }
        }
        return ScreenDocument(requestID: requestID, authMessages: messages, onboardingMessages: onboardingMessages, root: root)
    }

    private static func decodeNode(_ node: [String: Any], parent: String?, depth: Int,
                                   capability: ScreenCapability, portable: Bool, ids: inout Set<String>, forms: inout Int) throws -> ScreenNode {
        guard depth <= 6, ids.count < 100 else { throw ScreenFailure.invalidResponse }
        let item = try string(node, "item", max: 80)
        if portable, PresentationRegistry.accepts(item, parent: parent) {
            guard capability == .recovery || capability == .onboardingPresentation else { throw ScreenFailure.unsupported }
            let shared = try PresentationRegistry.decode(node)
            guard ids.insert(shared.id).inserted else { throw ScreenFailure.invalidResponse }
            var children: [ScreenNode] = []
            for raw in shared.children {
                children.append(try decodeNode(SwipeJSON.object(raw), parent: "AuthStack", depth: depth + 1, capability: capability, portable: portable, ids: &ids, forms: &forms))
            }
            return .init(id: shared.id, content: .portable(shared.component), children: children, presentation: shared.style)
        }

        let authSupported: Set<String> = ["AuthScreen", "AuthStack", "AuthNavigation", "AuthIntroduction", "AuthNotice", "AuthForm", "AuthField", "AuthActions", "AuthProgress", "AuthLegal"]
        let onboardingSupported: Set<String> = ["OnboardingScreen", "OnboardingNavigation", "AuthStack", "AuthIntroduction", "AuthNotice", "AuthProgress", "ProfileForm", "ProfileField", "ChoiceCard", "PhotoStarter", "Text", "OnboardingActions"]
        let supported = capability.supportsOnboarding ? onboardingSupported : authSupported
        guard supported.contains(item) else { throw ScreenFailure.unsupported }
        if capability == .legacyAuth && ["AuthStack", "AuthNotice"].contains(item) { throw ScreenFailure.unsupported }
        if item == "AuthLegal" && !capability.supportsAuthFlow { throw ScreenFailure.unsupported }
        if item == "AuthProgress" && !capability.supportsPresentation { throw ScreenFailure.unsupported }
        let permitted: Set<String>
        if capability.supportsOnboarding {
            switch parent {
            case nil: permitted = ["OnboardingScreen"]
            case "OnboardingScreen": permitted = onboardingSupported.subtracting(["OnboardingScreen", "ProfileField"])
            case "AuthStack": permitted = onboardingSupported.subtracting(["OnboardingScreen", "OnboardingNavigation", "ProfileField"])
            case "ProfileForm": permitted = ["ProfileField"]
            default: permitted = []
            }
        } else {
            switch parent {
            case nil: permitted = ["AuthScreen"]
            case "AuthScreen": permitted = ["AuthStack", "AuthNavigation", "AuthIntroduction", "AuthNotice", "AuthForm", "AuthActions", "AuthProgress", "AuthLegal"]
            case "AuthStack": permitted = ["AuthStack", "AuthIntroduction", "AuthNotice", "AuthForm", "AuthActions", "AuthProgress", "AuthLegal"]
            case "AuthForm": permitted = ["AuthField", "AuthNotice"]
            default: permitted = []
            }
        }
        guard permitted.contains(item) else { throw ScreenFailure.invalidResponse }
        let container = ["AuthScreen", "OnboardingScreen", "AuthStack", "AuthForm", "ProfileForm"].contains(item)
        try keys(node, required: container ? ["item", "id", "version", "parameters", "components"] : ["item", "id", "version", "parameters"], optional: capability.supportsPresentation ? ["presentation"] : [])
        let id = try identifier(node, "id")
        guard ids.insert(id).inserted else { throw ScreenFailure.invalidResponse }
        guard integer(node["version"]) == 1 else { throw ScreenFailure.unsupported }
        guard let p = node["parameters"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
        let rawChildren: [[String: Any]]
        if container {
            let maximum = ["AuthScreen", "OnboardingScreen"].contains(item) ? 16 : item == "AuthStack" ? 12 : (capability.supportsAuthFlow ? 4 : 3)
            guard let values = node["components"] as? [[String: Any]], !values.isEmpty, values.count <= maximum else { throw ScreenFailure.invalidResponse }
            rawChildren = values
        } else { rawChildren = [] }
        let children = try rawChildren.map { try decodeNode($0, parent: item, depth: depth + 1, capability: capability, portable: portable, ids: &ids, forms: &forms) }
        let content: ScreenNode.Content
        switch item {
        case "OnboardingScreen":
            try keys(p, required: capability == .onboardingPresentation ? ["screenId", "requiredNativeState", "messages"] : ["screenId", "requiredNativeState"])
            guard try string(p, "requiredNativeState") == "sessionVerified",
                  children.filter(\.isFooter).count <= 1,
                  children.filter({ switch $0.content { case .onboardingNavigation, .navigationHeader: return true; default: return false } }).count <= 1 else { throw ScreenFailure.invalidResponse }
            content = .authScreen(screenID: try string(p, "screenId", max: 80), requiredState: .sessionVerified)
        case "OnboardingNavigation":
            if capability == .onboardingPresentation {
                try keys(p, required: ["brand", "brandSize", "trailing"])
                guard try string(p, "brand") == "SCOUT" else { throw ScreenFailure.unsupported }
                let size = try string(p, "brandSize")
                guard ["compact", "regular"].contains(size), let trailing = p["trailing"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
                switch try string(trailing, "kind") {
                case "caption":
                    try keys(trailing, required: ["kind", "text"])
                    content = .navigationHeader(brandSize: size, caption: try string(trailing, "text", max: 80, allowEmpty: true), backLabel: nil, action: nil)
                case "button":
                    try keys(trailing, required: ["kind", "icon", "accessibilityLabel", "action"])
                    guard try string(trailing, "icon") == "back", let action = trailing["action"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
                    try keys(action, required: ["kind", "operation"])
                    guard try string(action, "kind") == "submit", try string(action, "operation") == "back" else { throw ScreenFailure.invalidResponse }
                    let decodedAction = ScreenAction.submit(.back)
                    content = .navigationHeader(brandSize: size, caption: "", backLabel: try string(trailing, "accessibilityLabel", max: 80), action: decodedAction)
                default: throw ScreenFailure.unsupported
                }
            } else {
                try keys(p, required: ["brand", "back", "caption"])
                guard try string(p, "brand") == "SCOUT" else { throw ScreenFailure.unsupported }
                content = .onboardingNavigation(back: try boolean(p["back"]), caption: try string(p, "caption", max: 80, allowEmpty: true))
            }
        case "ProfileForm":
            try keys(p, required: ["mode"])
            guard try string(p, "mode") == "basics" else { throw ScreenFailure.unsupported }
            forms += 1
            let fields = children.compactMap { node -> ProfileField? in
                if case let .profileField(field, _, _, _) = node.content { return field }; return nil
            }
            guard forms == 1, children.count == 2, Set(fields) == [.firstName, .age] else { throw ScreenFailure.invalidResponse }
            content = .profileForm
        case "ProfileField":
            try keys(p, required: ["field", "label", "placeholder", "helper"])
            guard let field = ProfileField(rawValue: try string(p, "field")) else { throw ScreenFailure.unsupported }
            content = .profileField(field: field, label: try string(p, "label", max: 80), placeholder: try string(p, "placeholder", max: 80, allowEmpty: true), helper: try string(p, "helper", max: 240, allowEmpty: true))
        case "ChoiceCard":
            try keys(p, required: ["value", "title", "detail", "status", "selected", "available"])
            let value = try string(p, "value")
            guard ["pickleball", "tennis"].contains(value) else { throw ScreenFailure.unsupported }
            content = .choice(value: value, title: try string(p, "title", max: 80), detail: try string(p, "detail", max: 240), status: try string(p, "status", max: 80), selected: try boolean(p["selected"]), available: try boolean(p["available"]))
        case "PhotoStarter":
            try keys(p, required: ["title", "detail", "available"])
            content = .photoStarter(title: try string(p, "title", max: 80), detail: try string(p, "detail", max: 240), available: try boolean(p["available"]))
        case "Text":
            try keys(p, required: ["text", "role"])
            let role = try string(p, "role")
            guard ["caption", "body", "headline", "label"].contains(role) else { throw ScreenFailure.unsupported }
            content = .text(text: try string(p, "text", max: 500), role: role)
        case "AuthScreen":
            try keys(p, required: (capability == .authMessages || capability == .recovery) ? ["screenId", "requiredNativeState", "messages"] : capability != .legacyAuth ? ["screenId", "requiredNativeState"] : ["screenId"])
            let state: NativeScreenState
            if capability != .legacyAuth {
                guard let parsed = NativeScreenState(rawValue: try string(p, "requiredNativeState")) else { throw ScreenFailure.unsupported }
                guard parsed != .confirmationPending || capability.supportsAuthFlow else { throw ScreenFailure.unsupported }
                if [.resetRequested, .passwordRecovery, .passwordUpdated, .recoveryExpired].contains(parsed) && capability != .recovery { throw ScreenFailure.unsupported }
                state = parsed
            } else { state = .public }
            guard children.filter(\.isFooter).count <= 1, children.filter({ if case .navigation = $0.content { return true }; return false }).count <= 1 else { throw ScreenFailure.invalidResponse }
            content = .authScreen(screenID: try identifier(p, "screenId"), requiredState: state)
        case "AuthProgress":
            try keys(p, required: ["label", "accessibilityLabel", "current", "total"])
            guard let current = integer(p["current"]), let total = integer(p["total"]), (1...12).contains(total), (0...total).contains(current) else { throw ScreenFailure.invalidResponse }
            content = .progress(label: try string(p, "label", max: 120), accessibilityLabel: try string(p, "accessibilityLabel", max: 240), current: current, total: total)
        case "AuthStack":
            try keys(p, required: ["spacing"])
            guard let spacing = StackSpacing(rawValue: try string(p, "spacing")) else { throw ScreenFailure.unsupported }
            content = .stack(spacing: spacing)
        case "AuthNavigation":
            try keys(p, required: ["brand", "back"])
            let back = try boolean(p["back"])
            guard !back, try string(p, "brand", max: 80) == "SCOUT" else { throw ScreenFailure.unsupported }
            content = .navigation(brand: try string(p, "brand", max: 80), back: back)
        case "AuthIntroduction":
            try keys(p, required: ["eyebrow", "title", "detail"])
            content = .introduction(eyebrow: try string(p, "eyebrow", max: 80, allowEmpty: capability.supportsOnboarding), title: try string(p, "title", max: 120), detail: try string(p, "detail", max: 240))
        case "AuthLegal":
            try keys(p, required: ["detail", "termsLabel", "privacyLabel"])
            content = .legal(detail: try string(p, "detail", max: 240), termsLabel: try string(p, "termsLabel", max: 80), privacyLabel: try string(p, "privacyLabel", max: 80))
        case "AuthNotice":
            try keys(p, required: ["title", "detail", "tone"])
            guard let tone = NoticeTone(rawValue: try string(p, "tone")) else { throw ScreenFailure.unsupported }
            content = .notice(title: try string(p, "title", max: 120), detail: try string(p, "detail", max: 240), tone: tone)
        case "AuthForm":
            try keys(p, required: ["mode"], optional: ["secondary"])
            forms += 1
            let fields = children.compactMap { child -> AuthField? in
                if case let .authField(field, _, _, _) = child.content { return field }
                return nil
            }
            let mode = try string(p, "mode")
            let expected: Set<AuthField>
            switch mode {
            case "passwordReset" where capability == .recovery: expected = [.email]
            case "updatePassword" where capability == .recovery: expected = [.password, .passwordConfirmation]
            case "signUp" where capability.supportsAuthFlow: expected = [.email, .password, .passwordConfirmation]
            case "signIn": expected = [.email, .password]
            default: throw ScreenFailure.invalidResponse
            }
            guard forms <= 1,
                  fields.count == expected.count, Set(fields) == expected,
                  children.count - fields.count <= 1 else { throw ScreenFailure.invalidResponse }
            content = .authForm(mode: mode, secondary: try optionalButton(p["secondary"], capability: capability))
        case "AuthField":
            try keys(p, required: ["field", "label", "placeholder", "helper"])
            guard let field = AuthField(rawValue: try string(p, "field")), (field != .passwordConfirmation || capability.supportsAuthFlow) else { throw ScreenFailure.unsupported }
            content = .authField(field: field, label: try string(p, "label", max: 80), placeholder: try string(p, "placeholder", max: 80), helper: try string(p, "helper", max: 240, allowEmpty: capability != .legacyAuth))
        case "AuthActions", "OnboardingActions":
            try keys(p, required: capability != .legacyAuth ? ["primary", "placement"] : ["primary"], optional: ["secondary"])
            let placement: ActionPlacement
            if capability != .legacyAuth {
                guard let parsed = ActionPlacement(rawValue: try string(p, "placement")) else { throw ScreenFailure.unsupported }
                placement = parsed
            } else { placement = parent == "AuthScreen" ? .footer : .inline }
            guard placement != .footer || parent == "AuthScreen" || parent == "OnboardingScreen", let primary = try optionalButton(p["primary"], capability: capability) else { throw ScreenFailure.invalidResponse }
            content = .actions(primary: primary, secondary: try optionalButton(p["secondary"], capability: capability), placement: placement)
        default: throw ScreenFailure.unsupported
        }
        return ScreenNode(id: id, content: content, children: children, presentation: try ComponentPresentation.decode(node["presentation"], component: item, onboarding: capability.supportsOnboarding, navigationSpacing: capability == .onboardingPresentation))
    }
    private static func optionalButton(_ value: Any?, capability: ScreenCapability) throws -> ScreenButton? {
        guard let value else { return nil }
        guard let button = value as? [String: Any], let action = button["action"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
        try keys(button, required: ["label", "action"], optional: capability.supportsPresentation ? ["presentation"] : [])
        let intent: ScreenAction
        switch try string(action, "kind") {
        case "submit" where capability.supportsOnboarding:
            try keys(action, required: ["kind", "operation"])
            guard let operation = OnboardingOperation(rawValue: try string(action, "operation")) else { throw ScreenFailure.unsupported }
            intent = .submit(operation)
        case "native" where capability.supportsOnboarding:
            try keys(action, required: ["kind", "operation"])
            let name = try string(action, "operation")
            if name == NativeAuthOperation.signOut.rawValue { intent = .native(.signOut) }
            else if let operation = OnboardingDeviceOperation(rawValue: name) { intent = .device(operation) }
            else { throw ScreenFailure.unsupported }
        case "native":
            try keys(action, required: ["kind", "operation"])
            guard let operation = NativeAuthOperation(rawValue: try string(action, "operation")) else { throw ScreenFailure.unsupported }
            guard operation != .signOut else { throw ScreenFailure.unsupported }
            guard operation == .signIn || capability.supportsAuthFlow else { throw ScreenFailure.unsupported }
            if [.sendPasswordReset, .updatePassword].contains(operation) && capability != .recovery { throw ScreenFailure.unsupported }
            intent = .native(operation)
        case "navigate" where !capability.supportsOnboarding:
            try keys(action, required: ["kind", "destination"])
            guard let destination = AuthDestination(rawValue: try string(action, "destination")) else { throw ScreenFailure.unsupported }
            guard capability.supportsAuthFlow ? (destination != .forgotPassword || capability == .recovery) : destination != .login else { throw ScreenFailure.unsupported }
            intent = .navigate(destination)
        default: throw ScreenFailure.unsupported
        }
        return ScreenButton(label: try string(button, "label", max: 80), action: intent, presentation: try ComponentPresentation.decode(button["presentation"], component: "Button"))
    }
    private static func string(_ object: [String: Any], _ key: String, max: Int = 2_000, allowEmpty: Bool = false) throws -> String {
        guard let value = object[key] as? String, (allowEmpty || !value.isEmpty), value.unicodeScalars.count <= max else { throw ScreenFailure.invalidResponse }
        return value
    }
    private static func identifier(_ object: [String: Any], _ key: String) throws -> String {
        let value = try string(object, key, max: 80)
        guard value.range(of: "^[a-z][a-zA-Z0-9_.-]{0,79}$", options: .regularExpression) != nil else { throw ScreenFailure.invalidResponse }
        return value
    }
    private static func boolean(_ value: Any?) throws -> Bool {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { throw ScreenFailure.invalidResponse }
        return number.boolValue
    }
    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue == Double(number.intValue) else { return nil }
        return number.intValue
    }
    private static func keys(_ object: [String: Any], required: Set<String>, optional: Set<String> = []) throws {
        let actual = Set(object.keys)
        guard required.isSubset(of: actual), actual.isSubset(of: required.union(optional)) else { throw ScreenFailure.invalidResponse }
    }
}
public enum AuthScreenRoute: String, Sendable { case login, createAccount, verifyEmail, forgotPassword, resetRequested, newPassword, passwordUpdated, recoveryExpired }
public protocol ScreenProviding: Sendable {
    func loginScreen() async throws -> ScreenDocument
    func screen(_ route: AuthScreenRoute) async throws -> ScreenDocument
}
public extension ScreenProviding {
    func screen(_ route: AuthScreenRoute) async throws -> ScreenDocument {
        guard route == .login else { throw ScreenFailure.unsupported }
        return try await loginScreen()
    }
}
