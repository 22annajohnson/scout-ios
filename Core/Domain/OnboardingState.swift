import Foundation

public enum OnboardingStep: String, Codable, CaseIterable, Sendable {
    case welcome, basics, location, sport, photo, ready
    public var index: Int { Self.allCases.firstIndex(of: self)! }
}
public enum OnboardingOptionalStatus: String, Codable, Sendable { case unset, saved, skipped }
public enum ProfileField: String, Sendable { case firstName, age }
public enum OnboardingOperation: String, Codable, Sendable {
    case start, saveBasics, saveLocation, skipLocation, saveSport, savePhoto, skipPhoto, back
}
public enum OnboardingValues: Equatable, Sendable {
    case none, basics(firstName: String, age: Int), location(latitude: Double, longitude: Double), sport(String), photo(UUID)
    public var object: [String: Any] {
        switch self {
        case .none: [:]
        case let .basics(name, age): ["firstName": name, "age": age]
        case let .location(latitude, longitude): ["latitude": latitude, "longitude": longitude]
        case .sport(let id): ["sportId": id]
        case .photo(let id): ["photoId": id.uuidString.lowercased()]
        }
    }
}
public struct OnboardingMutation: Equatable, Sendable {
    public let idempotencyKey: UUID
    public let expectedRevision: Int
    public let action: OnboardingOperation
    public let values: OnboardingValues
    public init(idempotencyKey: UUID = UUID(), expectedRevision: Int, action: OnboardingOperation, values: OnboardingValues = .none) {
        self.idempotencyKey = idempotencyKey; self.expectedRevision = expectedRevision; self.action = action; self.values = values
    }
    public func encoded() throws -> Data {
        try JSONSerialization.data(withJSONObject: ["idempotencyKey": idempotencyKey.uuidString.lowercased(),
            "expectedRevision": expectedRevision, "action": action.rawValue, "values": values.object], options: .sortedKeys)
    }
}

public enum OnboardingDeviceOperation: String, Sendable {
    case useLocation = "onboarding.useLocation", choosePhoto = "onboarding.choosePhoto"
}
