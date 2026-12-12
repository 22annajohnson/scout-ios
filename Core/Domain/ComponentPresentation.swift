import Foundation
import CoreFoundation

public enum PresentationColor: String, Equatable, Sendable {
    case primary = "text.primary", secondary = "text.secondary", inverse = "text.inverse"
    case mint = "accent.mint", cyan = "accent.cyan", blue = "accent.blue"
    case canvas = "surface.canvas", glass = "surface.glass", elevated = "surface.elevated", subtle = "surface.subtle"
    case border = "border.glass", clear
}
public enum PresentationAlignment: String, Equatable, Sendable { case leading, center, trailing }
public struct PresentationPadding: Equatable, Sendable {
    public let top: Int, trailing: Int, bottom: Int, leading: Int
}
public struct ComponentPresentation: Equatable, Sendable {
    public let foreground: PresentationColor?
    public let secondaryForeground: PresentationColor?
    public let accent: PresentationColor?
    public let background: PresentationColor?
    public let border: PresentationColor?
    public let backgroundEnd: PresentationColor?
    public let padding: PresentationPadding?
    public let spacing: Int?
    public let alignment: PresentationAlignment?

    static func decode(_ raw: Any?, component: String, onboarding: Bool = false, navigationSpacing: Bool = false) throws -> Self {
        let object: [String: Any]
        if let raw {
            guard let parsed = raw as? [String: Any] else { throw ScreenFailure.invalidResponse }
            object = parsed
        } else { object = [:] }
        let aliases = ["OnboardingScreen": "AuthScreen", "OnboardingNavigation": "AuthNavigation", "ProfileForm": "AuthForm", "ProfileField": "AuthField", "ChoiceCard": "AuthNotice", "PhotoStarter": "AuthNotice", "Text": "AuthIntroduction", "OnboardingActions": "AuthActions"]
        let component = onboarding ? aliases[component] ?? component : component
        var allowed: Set<String>
        switch component {
        case "AuthScreen": allowed = ["foreground", "accent", "background", "padding", "spacing", "alignment"]
        case "AuthStack": allowed = ["foreground", "background", "padding", "spacing", "alignment"]
        case "ProfileDetails": allowed = ["foreground", "secondaryForeground", "background", "border", "padding", "spacing", "alignment"]
        case "AuthNavigation": allowed = ["foreground", "background", "padding", "alignment"]
        case "AuthLegal": allowed = ["foreground", "accent", "background", "padding", "spacing", "alignment"]
        case "AuthIntroduction": allowed = ["foreground", "secondaryForeground", "accent", "background", "padding", "spacing", "alignment"]
        case "AuthNotice", "AuthField": allowed = ["foreground", "secondaryForeground", "accent", "background", "border", "padding", "spacing", "alignment"]
        case "AuthForm": allowed = ["foreground", "background", "border", "padding", "spacing", "alignment"]
        case "AuthActions": allowed = ["background", "padding", "spacing", "alignment"]
        case "AuthProgress": allowed = ["foreground", "accent", "background", "border", "padding", "spacing", "alignment"]
        case "Button": allowed = ["foreground", "background", "backgroundEnd", "padding"]
        default: throw ScreenFailure.unsupported
        }
        if onboarding && component == "AuthStack" { allowed.insert("border") }
        if navigationSpacing && component == "AuthNavigation" { allowed.insert("spacing") }
        guard Set(object.keys).isSubset(of: allowed) else { throw ScreenFailure.invalidResponse }
        let text: Set<PresentationColor> = [.primary, .secondary, .inverse, .mint, .cyan, .blue]
        let accents: Set<PresentationColor> = [.mint, .cyan, .blue]
        let surfaces: Set<PresentationColor> = [.canvas, .glass, .elevated, .subtle, .clear]
        func color(_ key: String, allowed: Set<PresentationColor>) throws -> PresentationColor? {
            guard let raw = object[key] else { return nil }
            guard let string = raw as? String, let token = PresentationColor(rawValue: string), allowed.contains(token) else { throw ScreenFailure.unsupported }
            return token
        }
        var padding: PresentationPadding?
        if let raw = object["padding"] {
            guard let values = raw as? [String: Any], Set(values.keys) == ["top", "trailing", "bottom", "leading"] else { throw ScreenFailure.invalidResponse }
            padding = try .init(top: boundedInteger(values["top"], maximum: 48), trailing: boundedInteger(values["trailing"], maximum: 48),
                                bottom: boundedInteger(values["bottom"], maximum: 48), leading: boundedInteger(values["leading"], maximum: 48))
        }
        var spacing: Int?
        if let raw = object["spacing"] { spacing = try boundedInteger(raw, maximum: 32) }
        var alignment: PresentationAlignment?
        if let raw = object["alignment"] {
            guard let string = raw as? String, let parsed = PresentationAlignment(rawValue: string) else { throw ScreenFailure.unsupported }
            alignment = parsed
        }
        guard object["backgroundEnd"] == nil || object["background"] != nil else { throw ScreenFailure.invalidResponse }
        let backgrounds = component == "Button" ? surfaces.union(accents) : surfaces
        return try .init(foreground: color("foreground", allowed: text), secondaryForeground: color("secondaryForeground", allowed: text),
                         accent: color("accent", allowed: accents), background: color("background", allowed: backgrounds),
                         border: color("border", allowed: [.border, .clear]), backgroundEnd: color("backgroundEnd", allowed: backgrounds),
                         padding: padding, spacing: spacing, alignment: alignment)
    }
    private static func boundedInteger(_ raw: Any?, maximum: Int) throws -> Int {
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue == Double(number.intValue), (0...maximum).contains(number.intValue) else { throw ScreenFailure.invalidResponse }
        return number.intValue
    }
}
