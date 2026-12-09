import Foundation

public protocol OnboardingProviding: Sendable {
    func load(userID: UUID) async throws -> OnboardingSnapshot
    func submit(_ mutation: OnboardingMutation, userID: UUID) async throws -> OnboardingSnapshot
    func upload(_ jpeg: Data, revision: Int, idempotencyKey: UUID, userID: UUID) async throws -> OnboardingPhotoReceipt
    func photo(_ photoID: UUID, userID: UUID) async throws -> Data
}
