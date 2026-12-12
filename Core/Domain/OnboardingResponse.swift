import Foundation
import CoreFoundation

public struct OnboardingSnapshot: Equatable, Sendable {
    public let userID: UUID
    public let revision: Int
    public let currentStep: OnboardingStep
    public let reachedStep: OnboardingStep
    public let completed: Bool
    public let firstName: String?
    public let age: Int?
    public let sportID: String?
    public let locationStatus: OnboardingOptionalStatus
    public let latitude: Double?
    public let longitude: Double?
    public let photoStatus: OnboardingOptionalStatus
    public let photoID: UUID?
    public let screen: ScreenDocument

    public static func decode(_ data: Data, expectedUserID: UUID, capability: ScreenCapability = .onboarding, portable: Bool = false) throws -> Self {
        guard capability == .onboarding || capability == .onboardingPresentation else { throw ScreenFailure.unsupported }
        let result = try OnboardingJSON.result(data)
        try OnboardingJSON.keys(result, ["userId", "revision", "currentStep", "reachedStep", "completed", "firstName", "age", "sportId", "locationStatus", "latitude", "longitude", "photoStatus", "photoId", "screen"])
        let userID = try OnboardingJSON.uuid(result["userId"])
        guard userID == expectedUserID else { throw ScreenFailure.unauthorized }
        let revision = try OnboardingJSON.integer(result["revision"], range: 0...9_007_199_254_740_991)
        guard let currentStep = OnboardingStep(rawValue: try OnboardingJSON.string(result["currentStep"])),
              let reachedStep = OnboardingStep(rawValue: try OnboardingJSON.string(result["reachedStep"])),
              currentStep.index <= reachedStep.index,
              let locationStatus = OnboardingOptionalStatus(rawValue: try OnboardingJSON.string(result["locationStatus"])),
              let photoStatus = OnboardingOptionalStatus(rawValue: try OnboardingJSON.string(result["photoStatus"])) else { throw ScreenFailure.invalidResponse }
        let completed = try OnboardingJSON.boolean(result["completed"])
        let firstName = try OnboardingJSON.nullable(result["firstName"]) { try OnboardingJSON.string($0, maximum: 80) }
        let age = try OnboardingJSON.nullable(result["age"]) { try OnboardingJSON.integer($0, range: 18...150) }
        let sportID = try OnboardingJSON.nullable(result["sportId"]) { try OnboardingJSON.string($0) }
        let latitude = try OnboardingJSON.nullable(result["latitude"]) { try OnboardingJSON.number($0, range: -90...90) }
        let longitude = try OnboardingJSON.nullable(result["longitude"]) { try OnboardingJSON.number($0, range: -180...180) }
        let photoID = try OnboardingJSON.nullable(result["photoId"], transform: OnboardingJSON.uuid)
        guard sportID == nil || sportID == "pickleball",
              (firstName == nil) == (age == nil),
              (locationStatus == .saved ? latitude != nil && longitude != nil : latitude == nil && longitude == nil),
              (photoStatus == .saved) == (photoID != nil),
              completed == (currentStep == .ready), completed == (reachedStep == .ready),
              !completed || (firstName != nil && age != nil && sportID != nil && locationStatus != .unset && photoStatus != .unset),
              let screenObject = result["screen"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
        let screen = try ScreenDocument.decode(JSONSerialization.data(withJSONObject: screenObject), capability: capability, portable: portable)
        return .init(userID: userID, revision: revision, currentStep: currentStep, reachedStep: reachedStep, completed: completed,
                     firstName: firstName, age: age, sportID: sportID, locationStatus: locationStatus, latitude: latitude,
                     longitude: longitude, photoStatus: photoStatus, photoID: photoID, screen: screen)
    }
}

public struct OnboardingPhotoReceipt: Equatable, Sendable {
    public let userID: UUID
    public let photoID: UUID
    public let revision: Int
    public static func decode(_ data: Data, expectedUserID: UUID) throws -> Self {
        let result = try OnboardingJSON.result(data)
        try OnboardingJSON.keys(result, ["userId", "photoId", "revision"])
        let userID = try OnboardingJSON.uuid(result["userId"])
        guard userID == expectedUserID else { throw ScreenFailure.unauthorized }
        return try .init(userID: userID, photoID: OnboardingJSON.uuid(result["photoId"]),
                         revision: OnboardingJSON.integer(result["revision"], range: 0...9_007_199_254_740_991))
    }
}

public struct OnboardingServiceError: Error, Equatable, Sendable {
    public let code: String
    public let message: String
    public let retryable: Bool
    public let fieldErrors: [String: String]
    public static func decode(_ data: Data) throws -> Self {
        let envelope = try OnboardingJSON.envelope(data, payload: "error")
        guard let error = envelope["error"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
        try OnboardingJSON.keys(error, ["code", "message", "retryable", "fieldErrors"])
        let code = try OnboardingJSON.string(error["code"])
        guard ["invalid_input", "invalid_transition", "already_completed", "revision_conflict", "idempotency_conflict", "photo_superseded", "photo_not_found", "storage_unavailable", "unauthenticated", "forbidden", "provider_unavailable", "unsupported_capability"].contains(code),
              let fields = error["fieldErrors"] as? [String: Any],
              Set(fields.keys).isSubset(of: ["firstName", "age", "sportId", "location", "photo"]) else { throw ScreenFailure.invalidResponse }
        return try .init(code: code, message: OnboardingJSON.string(error["message"], maximum: 240),
                         retryable: OnboardingJSON.boolean(error["retryable"]),
                         fieldErrors: fields.mapValues { try OnboardingJSON.string($0, maximum: 240) })
    }
}

private enum OnboardingJSON {
    static func envelope(_ data: Data, payload: String) throws -> [String: Any] {
        guard data.count <= 131_072, let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ScreenFailure.invalidResponse }
        try keys(object, ["version", "requestId", payload])
        _ = try integer(object["version"], range: 1...1)
        _ = try string(object["requestId"], maximum: 80)
        return object
    }
    static func result(_ data: Data) throws -> [String: Any] {
        let envelope = try envelope(data, payload: "result")
        guard let result = envelope["result"] as? [String: Any] else { throw ScreenFailure.invalidResponse }
        return result
    }
    static func keys(_ value: [String: Any], _ expected: Set<String>) throws {
        guard Set(value.keys) == expected else { throw ScreenFailure.invalidResponse }
    }
    static func string(_ value: Any?, maximum: Int = 80) throws -> String {
        guard let string = value as? String, (1...maximum).contains(string.unicodeScalars.count) else { throw ScreenFailure.invalidResponse }
        return string
    }
    static func uuid(_ value: Any?) throws -> UUID {
        let value = try string(value)
        guard let id = UUID(uuidString: value), id.uuidString.lowercased() == value else { throw ScreenFailure.invalidResponse }
        return id
    }
    static func boolean(_ value: Any?) throws -> Bool {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { throw ScreenFailure.invalidResponse }
        return number.boolValue
    }
    static func number(_ value: Any?, range: ClosedRange<Double>) throws -> Double {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite,
              range.contains(number.doubleValue) else { throw ScreenFailure.invalidResponse }
        return number.doubleValue
    }
    static func integer(_ value: Any?, range: ClosedRange<Int>) throws -> Int {
        let value = try number(value, range: Double(range.lowerBound)...Double(range.upperBound))
        guard value.rounded() == value else { throw ScreenFailure.invalidResponse }
        return Int(value)
    }
    static func nullable<T>(_ value: Any?, transform: (Any) throws -> T) throws -> T? {
        guard let value else { throw ScreenFailure.invalidResponse }
        if value is NSNull { return nil }
        return try transform(value)
    }
}
