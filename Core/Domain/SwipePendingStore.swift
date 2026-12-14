import Foundation

/// Small synchronous transactions prevent concurrent enqueue/acknowledgement from losing decisions.
/// Implementations must isolate both the authenticated actor and backend environment.
public protocol SwipePendingStoring: Sendable {
    func read(userID: UUID) throws -> [SwipeMutation]
    func write(_ mutations: [SwipeMutation], userID: UUID) throws
}

public enum SwipePendingStorageFailure: Error { case unavailable, invalid, full }

public struct SwipePendingSnapshot: Codable {
    public static let limit = 100
    public let version: Int
    public let userID: UUID
    private let stored: [SwipeMutation]
    private let expandedKeys: [UUID: Int]?
    private enum CodingKeys: String, CodingKey {
        case userID, version, expandedKeys
        case stored = "mutations"
    }
    public var mutations: [SwipeMutation] {
        stored.map { item in
            var copy = item
            copy.expandedMiles = expandedKeys?[item.idempotencyKey]
            return copy
        }
    }
    public init(userID: UUID, mutations: [SwipeMutation]) throws {
        guard mutations.count <= Self.limit else { throw SwipePendingStorageFailure.full }
        guard Set(mutations.map(\.idempotencyKey)).count == mutations.count,
              Set(mutations.map(\.candidateID)).count == mutations.count,
              !mutations.contains(where: { $0.candidateID == userID }) else { throw SwipePendingStorageFailure.invalid }
        version = 1; self.userID = userID; stored = mutations
        var keys: [UUID: Int] = [:]
        for item in mutations {
            if let miles = item.expandedMiles {
                guard (1...62).contains(miles) else { throw SwipePendingStorageFailure.invalid }
                keys[item.idempotencyKey] = miles
            }
        }
        expandedKeys = keys.isEmpty ? nil : keys
    }
    public static func decode(_ data: Data, userID: UUID) throws -> Self {
        guard data.count <= 32_768 else { throw SwipePendingStorageFailure.invalid }
        let value = try JSONDecoder().decode(Self.self, from: data)
        guard value.version == 1, value.userID == userID else { throw SwipePendingStorageFailure.invalid }
        return try Self(userID: userID, mutations: value.mutations)
    }
}
