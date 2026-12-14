import Foundation

public enum ProfileAction: Equatable, Sendable {
    case close, back, useLocation, choosePhoto, replacePhoto, removePhoto, makeMain, chooseTimeZone
    case editSection(ProfileSection), saveSection(ProfileSection)
    case editDay(Int), applyDay(Int), addRange(Int), removeRange(Int)
    case publish

    static func decode(_ raw: Any?) throws -> Self {
        let p = try SwipeJSON.object(raw)
        let operation = try SwipeJSON.string(p["operation"], max: 80)
        let sectionOperations = ["profile.editSection", "profile.saveSection"]
        let dayOperations = ["profile.editDay", "profile.applyDay", "profile.addRange", "profile.removeRange"]
        let fields: Set<String> = ["kind", "operation"]
        try SwipeJSON.keys(p, required: fields.union(sectionOperations.contains(operation) ? ["section"] : dayOperations.contains(operation) ? ["day"] : []))
        let submitted = operation == "profile.saveSection" || operation == "profile.publish"
        guard p["kind"] as? String == (submitted ? "submit" : "native") else { throw ScreenFailure.unsupported }
        switch operation {
        case "profile.close": return .close
        case "profile.back": return .back
        case "profile.useLocation": return .useLocation
        case "profile.choosePhoto": return .choosePhoto
        case "profile.replacePhoto": return .replacePhoto
        case "profile.removePhoto": return .removePhoto
        case "profile.makeMain": return .makeMain
        case "profile.chooseTimeZone": return .chooseTimeZone
        case "profile.publish": return .publish
        case "profile.editSection", "profile.saveSection":
            guard let raw = p["section"] as? String, let section = ProfileSection(rawValue: raw) else { throw ScreenFailure.unsupported }
            return submitted ? .saveSection(section) : .editSection(section)
        case "profile.editDay": return try .editDay(SwipeJSON.integer(p["day"], range: 1...7))
        case "profile.applyDay": return try .applyDay(SwipeJSON.integer(p["day"], range: 1...7))
        case "profile.addRange": return try .addRange(SwipeJSON.integer(p["day"], range: 1...7))
        case "profile.removeRange": return try .removeRange(SwipeJSON.integer(p["day"], range: 1...7))
        default: throw ScreenFailure.unsupported
        }
    }

    func validate(section: ProfileSection, day: Int?) throws {
        switch self {
        case let .editDay(value):
            guard section == .availability, day == nil, (1...7).contains(value) else { throw ScreenFailure.invalidResponse }
        case let .applyDay(value), let .addRange(value), let .removeRange(value):
            guard section == .availability, day == value else { throw ScreenFailure.invalidResponse }
        case let .saveSection(target):
            guard day == nil, target == section, target != .overview else { throw ScreenFailure.invalidResponse }
        case .publish:
            guard day == nil else { throw ScreenFailure.invalidResponse }
        case .useLocation:
            guard section == .location, day == nil else { throw ScreenFailure.invalidResponse }
        case .choosePhoto, .replacePhoto, .removePhoto, .makeMain:
            guard section == .photosBio, day == nil else { throw ScreenFailure.invalidResponse }
        case .chooseTimeZone:
            guard section == .availability, day == nil else { throw ScreenFailure.invalidResponse }
        default: break
        }
    }
}

public struct ProfileButton: Equatable, Sendable {
    public enum Style: String, Sendable { case primary, secondary, text }
    public let label: String
    public let style: Style
    public let action: ProfileAction
    public let presentation: ComponentPresentation
    static func decode(_ raw: Any?) throws -> Self {
        let p = try SwipeJSON.object(raw)
        try SwipeJSON.keys(p, required: ["label", "style", "action"], optional: ["presentation"])
        guard let rawStyle = p["style"] as? String, let style = Style(rawValue: rawStyle) else { throw ScreenFailure.unsupported }
        return try .init(label: SwipeJSON.string(p["label"], max: 80), style: style, action: ProfileAction.decode(p["action"]), presentation: ComponentPresentation.decode(p["presentation"], component: "Button"))
    }
}
