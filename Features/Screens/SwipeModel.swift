import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
public final class SwipeModel {
    public enum Phase: Equatable { case idle, loading, ready, exiting(SwipeDecision), failed }
    public private(set) var phase: Phase = .idle
    private(set) var retryPhase: Phase?
    var displayedPhase: Phase { retryPhase ?? phase }
    public private(set) var candidates: [SwipeCandidate] = []
    public private(set) var message: String?
    public private(set) var unauthorized = false
    public private(set) var needsProfile = false
    public private(set) var outbox: [SwipeMutation] = []
    public private(set) var outboxMessage: String?
    public private(set) var canDiscardPending = false
    public private(set) var sending = false
    public struct ConfirmedMatch: Identifiable {
        public let id: UUID
        public let event: MatchEvent
        public let candidate: SwipeCandidate
    }
    public private(set) var confirmedMatches: [ConfirmedMatch] = []
    public private(set) var restoredMatchNotice = false
    private var contexts: [UUID: SwipeCandidate] = [:]
    private var shownMatchIDs: Set<UUID> = []
    private var freshMutations: Set<UUID> = []
    private var pendingCelebrations: [UUID: SwipeCandidate] = [:]
    private var celebrationWorker: Task<Void, Never>?
    var canOpenMatchInbox: Bool { provider is any MatchInboxProviding && confirmedMatch != nil }
    public var confirmedMatch: ConfirmedMatch? { confirmedMatches.first }
    public func dismissMatch() { if !confirmedMatches.isEmpty { confirmedMatches.removeFirst(); prunePhotoWork() } }

    public var pending: SwipeMutation? { outbox.first }
    struct PhotoKey: Hashable { let candidateID: UUID; let photoID: UUID }
    private(set) var photos: [PhotoKey: Data] = [:]
    static let photoByteLimit = 16 * 1024 * 1024
    static let photoCountLimit = 24
    private var photoOrder: [PhotoKey] = []
    private var messages: [SwipeMessage: String] = [:]
    private let provider: any SwipeProviding
    private var userID: UUID?
    private var generation = UUID()
    private var loadingPhotos: [PhotoKey: (id: UUID, task: Task<Data, Error>)] = [:]
    private var handled: Set<UUID> = []
    private var worker: Task<Void, Never>?
    private var restored = false
    public init(provider: any SwipeProviding) { self.provider = provider }
    public private(set) var expansionMiles: Int?
    public private(set) var savedMiles: Int?
    public private(set) var previousMiles: Int?
    public private(set) var savingRadius = false
    public private(set) var radiusError: String?
    public func declineExpansion() {
        guard !savingRadius else { return }
        expansionMiles = nil
        radiusError = nil
    }
    public func changeRadius(miles: Int, save: (Int) async throws -> Void) async {
        guard let userID, phase == .ready, !savingRadius, (1...62).contains(miles) else { return }
        let restoring = previousMiles == miles
        guard restoring || (current == nil && outbox.isEmpty && miles <= (expansionMiles ?? 0) && miles > (savedMiles ?? 61)) else { return }
        let epoch = generation
        savingRadius = true
        radiusError = nil
        do {
            try await save(miles)
            guard generation == epoch else { return }
            let previous = savedMiles
            savedMiles = miles
            savingRadius = false
            await refreshPreferences(userID: userID)
            if generation == epoch, !restoring { previousMiles = previous }
        } catch {
            guard generation == epoch else { return }
            savingRadius = false
            radiusError = (error as? ProfileServiceError)?.message ?? "Couldn't save the radius. Try again or check your profile."
        }
    }
    public var current: SwipeCandidate? { candidates.first }
    public var canDecide: Bool { !savingRadius && phase == .ready && restored && current != nil && !needsProfile && !outbox.contains(where: { $0.candidateID == current?.id }) && outbox.count < SwipePendingSnapshot.limit }
    public func text(_ key: SwipeMessage) -> String { messages[key] ?? key.fallback }
    public func clear() {
        expansionMiles = nil; previousMiles = nil; radiusError = nil; savingRadius = false; savedMiles = nil
        worker?.cancel(); worker = nil; celebrationWorker?.cancel(); celebrationWorker = nil
        freshMutations = []; pendingCelebrations = [:]; generation = UUID(); userID = nil
        for request in loadingPhotos.values { request.task.cancel() }
        candidates = []; photos = [:]; photoOrder = []; messages = [:]; loadingPhotos = [:]; handled = []
        contexts = [:]; confirmedMatches = []; shownMatchIDs = []; restoredMatchNotice = false
        outbox = []; outboxMessage = nil; canDiscardPending = false; sending = false; restored = false
        retryPhase = nil; phase = .idle; message = nil; unauthorized = false; needsProfile = false
        // Keep the durable account-scoped outbox. Only the same verified actor may resume it.
    }
    private var loadID = UUID()
    public func refreshPreferences(userID: UUID) async {
        guard self.userID == userID, !needsProfile else { return }
        if case .exiting = phase { return }
        candidates = []; previousMiles = nil; radiusError = nil; savingRadius = false; savedMiles = nil; phase = .idle
        prunePhotoWork()
        await load(userID: userID)
    }
    public func load(userID: UUID) async { await load(userID: userID, retrying: false) }
    private func load(userID: UUID, retrying: Bool) async {
        if self.userID != userID { clear(); self.userID = userID }
        guard !savingRadius, phase != .loading else { return }
        if case .exiting = phase { return }
        let epoch = generation
        let requestID = UUID(); loadID = requestID
        // Lock the request immediately, but keep the previous empty/error layout intact.
        retryPhase = retrying && current == nil && (phase == .ready || phase == .failed) ? phase : nil
        if retryPhase == nil { message = nil }
        phase = .loading; expansionMiles = nil
        defer { if generation == epoch, loadID == requestID { retryPhase = nil } }
        do {
            if !restored {
                outbox = try provider.pendingStore.read(userID: userID)
                handled.formUnion(outbox.map(\.candidateID)); restored = true
            }
            let deck = try await provider.load(userID: userID)
            guard generation == epoch, loadID == requestID else { return }
            guard deck.userID == userID else { throw ScreenFailure.unauthorized }
            for candidate in deck.candidates { contexts[candidate.id] = candidate }
            candidates = deck.candidates.filter { !handled.contains($0.id) }
            prunePhotoWork()
            expansionMiles = deck.expansionMiles; savedMiles = deck.savedMiles
            messages = deck.messages; message = nil; phase = .ready
            startWorker()
        } catch {
            guard generation == epoch, loadID == requestID else { return }
            fail(error, fallback: restored ? .loadFailed : .queueStorageFailed)
        }
    }
    public func decide(_ decision: SwipeDecision) async {
        guard canDecide, let candidate = current, let userID else { return }
        let mutation = SwipeMutation(candidateID: candidate.id, decision: decision)
        do {
            // Local durability is the only prerequisite for animation; never wait for the network.
            try provider.pendingStore.write(outbox + [mutation], userID: userID)
            outbox.append(mutation); freshMutations.insert(mutation.idempotencyKey); handled.insert(candidate.id); message = nil
            phase = .exiting(decision)
            startWorker()
        } catch { message = text(.queueStorageFailed) }
    }
    public func retry() async {
        if !outbox.isEmpty {
            if needsProfile, let pending, current?.id == pending.candidateID { phase = .exiting(pending.decision) }
            needsProfile = false; outboxMessage = nil; canDiscardPending = false; startWorker()
        }
        else if let userID { await load(userID: userID, retrying: true) }
    }
    public func discardRejectedDecision() {
        guard canDiscardPending, !sending, let first = outbox.first, let userID else { return }
        do {
            let remaining = Array(outbox.dropFirst())
            try provider.pendingStore.write(remaining, userID: userID)
            outbox = remaining; outboxMessage = nil; canDiscardPending = false
            handled.insert(first.candidateID)
            startWorker()
        } catch { outboxMessage = text(.queueStorageFailed) }
    }
    public func resumePending() { if outboxMessage == nil { startWorker() }; reconcileCelebrations() }
    private func startWorker() {
        guard worker == nil, restored, !outbox.isEmpty, outboxMessage == nil, let userID else { return }
        let epoch = generation
        worker = Task { [weak self] in
            guard let self else { return }
            await self.drain(userID: userID, epoch: epoch)
        }
    }
    private func drain(userID: UUID, epoch: UUID) async {
        guard generation == epoch, self.userID == userID, !Task.isCancelled else { return }
        sending = true
        defer { if generation == epoch { sending = false; worker = nil } }
        while generation == epoch, !Task.isCancelled, let mutation = outbox.first {
            do {
                let receipt = try await provider.submit(mutation, userID: userID)
                guard generation == epoch, !Task.isCancelled else { return }
                guard receipt.userID == userID, receipt.mutation == mutation else { throw ScreenFailure.invalidResponse }
                // Enqueues may have occurred while awaiting transport. Acknowledge the current array.
                let remaining = outbox.filter { $0.idempotencyKey != mutation.idempotencyKey }
                do { try provider.pendingStore.write(remaining, userID: userID) }
                catch { outboxMessage = text(.queueStorageFailed); return }
                outbox = remaining
                let fresh = freshMutations.remove(mutation.idempotencyKey) != nil
                if let matchID = receipt.matchID, !shownMatchIDs.contains(matchID) {
                    if fresh, let candidate = contexts[mutation.candidateID] {
                        pendingCelebrations[matchID] = candidate
                        reconcileCelebrations()
                    } else { restoredMatchNotice = true }
                }
                prunePhotoWork()
            } catch {
                guard generation == epoch, !Task.isCancelled else { return }
                if error as? ScreenFailure == .unauthorized { unauthorized = true }
                if let service = error as? SwipeServiceError {
                    outboxMessage = service.message; canDiscardPending = !service.retryable
                    if service.code == "profile_required" {
                        needsProfile = true; canDiscardPending = false
                        if let candidate = contexts[mutation.candidateID] {
                            candidates.removeAll { $0.id == candidate.id }; candidates.insert(candidate, at: 0)
                        }
                        phase = .ready
                    }
                    if service.code == "unauthenticated" { unauthorized = true; canDiscardPending = false }
                } else { outboxMessage = text(.actionFailed) }
                return
            }
        }
        if generation == epoch, candidates.isEmpty, phase == .ready {
            await load(userID: userID)
        }
    }
    private func reconcileCelebrations() {
        guard celebrationWorker == nil, !pendingCelebrations.isEmpty,
              let inbox = provider as? any MatchInboxProviding, let userID else { return }
        let epoch = generation
        celebrationWorker = Task { [weak self] in
            guard let self, generation == epoch, !Task.isCancelled else { return }
            defer { if generation == epoch { celebrationWorker = nil } }
            for (matchID, candidate) in pendingCelebrations {
                do {
                    let event = try await inbox.match(matchID, userID: userID)
                    guard generation == epoch, !Task.isCancelled else { return }
                    guard event.peerID == candidate.id else { throw ScreenFailure.invalidResponse }
                    if event.celebrationPending && event.available {
                        // Persist delivery before presentation; a restored receipt must never celebrate again.
                        try await inbox.acknowledge(event.id, kind: .celebration, userID: userID)
                        guard generation == epoch, !Task.isCancelled else { return }
                        if shownMatchIDs.insert(matchID).inserted { confirmedMatches.append(.init(id: matchID, event: event, candidate: candidate)) }
                    }
                    pendingCelebrations[matchID] = nil
                } catch {
                    guard generation == epoch else { return }
                    if error as? ScreenFailure == .unauthorized { unauthorized = true }
                    // The saved match is in the inbox; retry delivery on the next foreground refresh.
                }
            }
            prunePhotoWork()
        }
    }
    public func finishExit(candidateID: UUID) async {
        guard case .exiting = phase, current?.id == candidateID, let userID else { return }
        candidates.removeFirst(); phase = .ready
        prunePhotoWork()
        if candidates.isEmpty { await load(userID: userID) }
    }
    func imageData(photoID: UUID, candidateID: UUID) -> Data? { photos[PhotoKey(candidateID: candidateID, photoID: photoID)] }
    public func photo(_ photo: SwipePhoto, candidateID: UUID) async {
        let key = PhotoKey(candidateID: candidateID, photoID: photo.id)
        guard let userID, visiblePhotoCandidates.contains(candidateID),
              contexts[candidateID]?.root.children.contains(where: { node in
                  if case .gallery(let photos, _) = node.content { return photos.contains { $0.id == photo.id } }
                  return false
              }) == true else { return }
        if photos[key] != nil { touchPhoto(key); return }
        let epoch = generation
        // Model-owned work survives the next-card preview becoming the visible card.
        // Multiple views await one request; cancellation of a view does not restart the download.
        let request: (id: UUID, task: Task<Data, Error>)
        if let existing = loadingPhotos[key] { request = existing }
        else {
            request = (UUID(), Task { [provider] in
                try Task.checkCancellation()
                return try await provider.photo(photo.id, candidateID: candidateID, userID: userID)
            })
            loadingPhotos[key] = request
        }
        defer { if generation == epoch, loadingPhotos[key]?.id == request.id { loadingPhotos[key] = nil } }
        do {
            let data = try await request.task.value
            guard generation == epoch, loadingPhotos[key]?.id == request.id,
                  visiblePhotoCandidates.contains(candidateID), data.count <= 2_097_152 else { return }
            photos[key] = data
            touchPhoto(key); trimPhotos()
        } catch {
            if generation == epoch, loadingPhotos[key]?.id == request.id, error as? ScreenFailure == .unauthorized { unauthorized = true }
        }
    }
    private var visiblePhotoCandidates: Set<UUID> {
        Set(candidates.prefix(2).map(\.id) + confirmedMatches.prefix(1).map { $0.candidate.id })
    }
    private func touchPhoto(_ key: PhotoKey) {
        photoOrder.removeAll { $0 == key }; photoOrder.append(key)
    }
    private func trimPhotos() {
        var bytes = photos.values.reduce(0) { $0 + $1.count }
        let preferred = visiblePhotoCandidates
        while photos.count > Self.photoCountLimit || bytes > Self.photoByteLimit {
            guard let key = photoOrder.first(where: { !preferred.contains($0.candidateID) }) ?? photoOrder.first else { break }
            bytes -= photos.removeValue(forKey: key)?.count ?? 0
            photoOrder.removeAll { $0 == key }
        }
    }
    private func prunePhotoWork() {
        let visible = visiblePhotoCandidates
        for key in Array(loadingPhotos.keys) where !visible.contains(key.candidateID) {
            loadingPhotos.removeValue(forKey: key)?.task.cancel()
        }
        let needed = Set(candidates.map(\.id) + outbox.map(\.candidateID) + confirmedMatches.map { $0.candidate.id } + pendingCelebrations.values.map(\.id))
        contexts = contexts.filter { needed.contains($0.key) }
        trimPhotos()
    }
    private func fail(_ error: Error, fallback: SwipeMessage) {
        phase = .failed
        if error as? ScreenFailure == .unauthorized { unauthorized = true }
        if let service = error as? SwipeServiceError {
            message = service.message
            if service.code == "unauthenticated" { unauthorized = true }
        } else { message = text(fallback) }
    }
}
