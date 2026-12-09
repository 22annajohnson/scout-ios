import Foundation

/// Native permission/picker results are submitted only after an explicit user action.
public struct OnboardingArea: Equatable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude; self.longitude = longitude
    }
}
public enum OnboardingDeviceFailure: Error, Equatable, Sendable { case denied, unavailable, invalidPhoto }
@MainActor public protocol OnboardingLocationProviding {
    func requestArea() async throws -> OnboardingArea
}
public protocol OnboardingPhotoPreparing: Sendable {
    func prepare(_ data: Data) async throws -> Data
}
