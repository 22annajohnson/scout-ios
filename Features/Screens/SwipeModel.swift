import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
public final class SwipeModel {
    public enum Phase: Equatable { case idle, loading, ready, submitting, saved(SwipeDecision), failed }
    public private(set) var phase: Phase = .idle
    public private(set) var candidates: [SwipeCandidate] = []
    public private(set) var message: String?
    public private(set) var unauthorized = false
    public private(set) var pending: SwipeMutation?
    struct PhotoKey: Hashable { let candidateID: UUID; let photoID: UUID }
    private(set) var photos: [PhotoKey: Data] = [:]
    private var messages: [SwipeMessage: String] = [:]
    private let provider: any SwipeProviding
    private var userID: UUID?
    private var generation = UUID()
    private var loadingPhotos: Set<PhotoKey> = []
    private var refreshRequired = false
    public init(provider: any SwipeProviding) { self.provider = provider }
    public var current: SwipeCandidate? { candidates.first }
    public var canDecide: Bool { phase == .ready && pending == nil && current != nil }
    public func text(_ key: SwipeMessage) -> String { messages[key] ?? key.fallback }
    public func clear() {
        generation = UUID(); userID = nil; candidates = []; photos = [:]; messages = [:]
        loadingPhotos = []; pending = nil; phase = .idle; message = nil; unauthorized = false
        refreshRequired = false
    }
    public func load(userID: UUID) async {
        if self.userID != userID { clear(); self.userID = userID }
        guard phase != .loading, phase != .submitting, pending == nil else { return }
        let epoch = generation
        phase = .loading; message = nil
        do {
            let deck = try await provider.load(userID: userID)
            guard generation == epoch else { return }
            guard deck.userID == userID else { throw ScreenFailure.unauthorized }
            candidates = deck.candidates; messages = deck.messages; photos = [:]; phase = .ready
        } catch {
            guard generation == epoch else { return }
            fail(error, fallback: .loadFailed)
        }
    }
    public func decide(_ decision: SwipeDecision) async {
        guard canDecide, let candidate = current else { return }
        pending = SwipeMutation(candidateID: candidate.id, decision: decision)
        await sendPending()
    }
    public func retry() async {
        if refreshRequired {
            pending = nil; refreshRequired = false
            if let userID { await load(userID: userID) }
            return
        }
        if pending != nil { await sendPending() }
        else if let userID { await load(userID: userID) }
    }
    private func sendPending() async {
        guard phase != .submitting, let mutation = pending, let userID, current?.id == mutation.candidateID else { return }
        let epoch = generation
        phase = .submitting; message = nil
        do {
            let receipt = try await provider.submit(mutation, userID: userID)
            guard generation == epoch else { return }
            guard receipt.userID == userID, receipt.mutation == mutation else { throw ScreenFailure.invalidResponse }
            // Keep the saved card until its exit animation completes; no second decision can enter.
            phase = .saved(mutation.decision)
        } catch {
            guard generation == epoch else { return }
            fail(error, fallback: .actionFailed)
        }
    }
    public func finishExit(candidateID: UUID) async {
        guard case .saved = phase, current?.id == candidateID, let userID else { return }
        candidates.removeFirst(); pending = nil; phase = .ready
        if candidates.isEmpty { await load(userID: userID) }
    }
    func imageData(photoID: UUID, candidateID: UUID) -> Data? { photos[PhotoKey(candidateID: candidateID, photoID: photoID)] }
    public func photo(_ photo: SwipePhoto, candidateID: UUID) async {
        let key = PhotoKey(candidateID: candidateID, photoID: photo.id)
        guard let userID, candidates.contains(where: { $0.id == candidateID }), photos[key] == nil,
              loadingPhotos.insert(key).inserted else { return }
        let epoch = generation
        defer { if generation == epoch { loadingPhotos.remove(key) } }
        do {
            let data = try await provider.photo(photo.id, candidateID: candidateID, userID: userID)
            guard generation == epoch, candidates.contains(where: { $0.id == candidateID }) else { return }
            photos[key] = data
        } catch { if generation == epoch, error as? ScreenFailure == .unauthorized { unauthorized = true } }
    }
    private func fail(_ error: Error, fallback: SwipeMessage) {
        phase = .failed
        if error as? ScreenFailure == .unauthorized { unauthorized = true }
        if let service = error as? SwipeServiceError {
            message = service.message
            refreshRequired = !service.retryable
            if service.code == "unauthenticated" { unauthorized = true }
        } else { message = text(fallback) }
    }
}
