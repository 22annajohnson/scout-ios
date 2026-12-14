import Foundation

public enum ProfileSection: String, Codable, CaseIterable, Sendable {
    case overview, basics, photosBio, game, location, availability
}
public enum ProfileSkill: String, Codable, CaseIterable, Sendable {
    case justStarting, gettingComfortable, confident
}
public enum ProfileIntensity: String, Codable, CaseIterable, Sendable { case goodCompany, challenge }
public enum ProfileIntent: String, Codable, CaseIterable, Sendable {
    case regularPartner, pickupGames, learnTogether, tournaments
}
public struct ProfileLocation: Codable, Equatable, Sendable {
    public var latitude, longitude: Double
    public var radiusMiles: Int
    public init(latitude: Double, longitude: Double, radiusMiles: Int) {
        self.latitude = latitude; self.longitude = longitude; self.radiusMiles = radiusMiles
    }
}

/// Private editable values. Publication and swipe eligibility are always supplied by the server.
public struct ProfileDraft: Codable, Equatable, Sendable {
    public var firstName: String?
    public var age: Int?
    public var sportId: String?
    public var photoIds: [UUID]
    public var bio: String
    public var skill: ProfileSkill?
    public var intensity: ProfileIntensity?
    public var intents: [ProfileIntent]
    public var location: ProfileLocation?
    public var availability: AvailabilitySchedule?
    public init(firstName: String? = nil, age: Int? = nil, sportId: String? = nil, photoIds: [UUID] = [], bio: String = "", skill: ProfileSkill? = nil, intensity: ProfileIntensity? = nil, intents: [ProfileIntent] = [], location: ProfileLocation? = nil, availability: AvailabilitySchedule? = nil) {
        self.firstName = firstName; self.age = age; self.sportId = sportId; self.photoIds = photoIds
        self.bio = bio; self.skill = skill; self.intensity = intensity; self.intents = intents
        self.location = location; self.availability = availability
    }
}

/// A frozen section mutation can be persisted and retried without changing its key or body.
/// Explicit nulls matter: clearing a private optional field is different from omitting it.
public struct ProfileMutation: Encodable, Sendable {
    public enum Change: Sendable {
        case basics(firstName: String, age: Int)
        case photosBio(photoIds: [UUID], bio: String)
        case game(skill: ProfileSkill?, intensity: ProfileIntensity?, intents: [ProfileIntent])
        case location(ProfileLocation?)
        case availability(AvailabilitySchedule?)
        case resume(ProfileSection)
        case publish
    }
    public let idempotencyKey: UUID
    public let expectedRevision: Int
    public let change: Change
    public init(idempotencyKey: UUID = UUID(), expectedRevision: Int, change: Change) {
        self.idempotencyKey = idempotencyKey; self.expectedRevision = expectedRevision; self.change = change
    }
    private enum CodingKeys: String, CodingKey {
        case idempotencyKey, expectedRevision, operation, firstName, age, sportId, photoIds, bio
        case skill, intensity, intents, location, availability, section
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(idempotencyKey.uuidString.lowercased(), forKey: .idempotencyKey)
        try c.encode(expectedRevision, forKey: .expectedRevision)
        switch change {
        case let .basics(firstName, age):
            try c.encode("saveBasics", forKey: .operation)
            try c.encode(firstName, forKey: .firstName); try c.encode(age, forKey: .age)
            try c.encode("pickleball", forKey: .sportId)
        case let .photosBio(ids, bio):
            try c.encode("savePhotosBio", forKey: .operation)
            try c.encode(ids.map { $0.uuidString.lowercased() }, forKey: .photoIds)
            try c.encode(bio, forKey: .bio)
        case let .game(skill, intensity, intents):
            try c.encode("saveGame", forKey: .operation)
            try c.encode(skill, forKey: .skill); try c.encode(intensity, forKey: .intensity)
            try c.encode(intents, forKey: .intents)
        case let .location(value):
            try c.encode("saveLocation", forKey: .operation); try c.encode(value, forKey: .location)
        case let .availability(value):
            try c.encode("saveAvailability", forKey: .operation); try c.encode(value, forKey: .availability)
        case let .resume(section):
            try c.encode("saveResume", forKey: .operation); try c.encode(section, forKey: .section)
        case .publish:
            try c.encode("publish", forKey: .operation)
        }
    }
    public func encoded() throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}

extension ProfileDraft {
    static func decode(_ raw: Any?) throws -> Self {
        let p = try SwipeJSON.object(raw)
        try SwipeJSON.keys(p, required: ["firstName", "age", "sportId", "photoIds", "bio", "skill", "intensity", "intents", "location", "availability"])
        let name = p["firstName"] is NSNull ? nil : try SwipeJSON.string(p["firstName"], max: 80)
        let age = p["age"] is NSNull ? nil : try SwipeJSON.integer(p["age"], range: 18...150)
        let sport = p["sportId"] is NSNull ? nil : try SwipeJSON.string(p["sportId"], max: 80)
        guard sport == nil || sport == "pickleball" else { throw ScreenFailure.unsupported }
        let ids = try SwipeJSON.array(p["photoIds"], min: 0, max: 3).map { try SwipeJSON.uuid($0) }
        guard Set(ids).count == ids.count, let bio = p["bio"] as? String, bio.unicodeScalars.count <= 200 else { throw ScreenFailure.invalidResponse }
        let skill: ProfileSkill? = try optionalEnum(p["skill"])
        let intensity: ProfileIntensity? = try optionalEnum(p["intensity"])
        let intents: [ProfileIntent] = try SwipeJSON.array(p["intents"], min: 0, max: 4).map {
            guard let raw = $0 as? String, let value = ProfileIntent(rawValue: raw) else { throw ScreenFailure.unsupported }
            return value
        }
        guard Set(intents).count == intents.count else { throw ScreenFailure.invalidResponse }
        let location: ProfileLocation?
        if p["location"] is NSNull { location = nil }
        else {
            let l = try SwipeJSON.object(p["location"])
            try SwipeJSON.keys(l, required: ["latitude", "longitude", "radiusMiles"])
            location = try .init(latitude: SwipeJSON.number(l["latitude"], range: -90...90), longitude: SwipeJSON.number(l["longitude"], range: -180...180), radiusMiles: SwipeJSON.integer(l["radiusMiles"], range: 1...62))
        }
        let schedule = p["availability"] is NSNull ? nil : try AvailabilitySchedule.decode(p["availability"])
        return .init(firstName: name, age: age, sportId: sport, photoIds: ids, bio: bio, skill: skill, intensity: intensity, intents: intents, location: location, availability: schedule)
    }
    private static func optionalEnum<T: RawRepresentable>(_ raw: Any?) throws -> T? where T.RawValue == String {
        if raw is NSNull { return nil }
        guard let string = raw as? String, let value = T(rawValue: string) else { throw ScreenFailure.unsupported }
        return value
    }
}

extension AvailabilitySchedule {
    static func decode(_ raw: Any?) throws -> Self {
        let p = try SwipeJSON.object(raw)
        try SwipeJSON.keys(p, required: ["timeZone", "days"])
        let days = try SwipeJSON.array(p["days"], min: 7, max: 7).map { raw -> AvailabilityDay in
            let day = try SwipeJSON.object(raw)
            try SwipeJSON.keys(day, required: ["day", "ranges"])
            let ranges = try SwipeJSON.array(day["ranges"], min: 0, max: 8).map { raw -> AvailabilityRange in
                let r = try SwipeJSON.object(raw)
                try SwipeJSON.keys(r, required: ["startMinute", "endMinute", "endsNextDay"])
                return try .init(startMinute: SwipeJSON.integer(r["startMinute"], range: 0...1425), endMinute: SwipeJSON.integer(r["endMinute"], range: 0...1440), endsNextDay: SwipeJSON.boolean(r["endsNextDay"]))
            }
            return try .init(day: SwipeJSON.integer(day["day"], range: 1...7), ranges: ranges)
        }
        let result = try Self(timeZone: SwipeJSON.string(p["timeZone"], max: 80), days: days)
        do {
            // Saved schedules must already be canonical; decoding never silently edits server state.
            guard try result.normalized() == result else { throw ScreenFailure.invalidResponse }
        } catch { throw ScreenFailure.invalidResponse }
        return result
    }
}
