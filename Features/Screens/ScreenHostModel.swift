import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
public final class ScreenHostModel {
    public enum State: Equatable { case idle, loading, loaded(ScreenDocument), failed(ScreenFailure) }
    public private(set) var state: State = .idle
    private let provider: any ScreenProviding
    private var generation = UUID()
    public init(provider: any ScreenProviding) { self.provider = provider }

    public func load() async {
        let request = UUID()
        generation = request
        state = .loading
        do {
            let document = try await provider.loginScreen()
            guard generation == request, !Task.isCancelled else { return }
            state = .loaded(document)
        } catch {
            guard generation == request, !Task.isCancelled else { return }
            state = .failed(error as? ScreenFailure ?? .unavailable)
        }
    }

    /// Call on exit/account changes; late requests must never repopulate a cleared host.
    public func reset() { generation = UUID(); state = .idle }
}
