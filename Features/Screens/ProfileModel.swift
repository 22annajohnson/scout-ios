import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
public final class ProfileModel {
    public private(set) var snapshot: ProfileSnapshot?
    public private(set) var local: ProfileLocalDraft?
    public enum Phase: Equatable {
        case idle, loading, savingDraft, savingRadius, publishing, uploadingPhoto, discarding, unauthorized
    }
    public private(set) var phase: Phase = .idle
    public var busy: Bool { phase != .idle }
    public private(set) var message: String?
    public private(set) var fieldErrors: [String: String] = [:]
    public var draft: ProfileDraft? { local?.draft }
    public var section: ProfileSection { local?.section ?? .overview }
    public var canSwipe: Bool { snapshot?.canSwipe == true }
    private(set) var primaryPhoto: Data?
    func refreshPrimaryPhoto() async {
        primaryPhoto = nil
        guard let id = draft?.photoIds.first else { return }
        let data = try? await photo(id)
        guard !Task.isCancelled, draft?.photoIds.first == id, let data else { return }
        primaryPhoto = data
    }

    private let provider: any ProfileProviding
    private let store: any ProfileDraftStoring
    private var userID: UUID?
    private var generation = UUID()
    private var radiusAttempt: ProfileRadiusChange?
    private enum SyncPolicy { case automatic, explicit }
    private var syncPolicy: SyncPolicy = .automatic
    private var debounce: Task<Void, Never>?
    private var drainTask: Task<Void, Never>?
    public init(provider: any ProfileProviding, store: any ProfileDraftStoring) { self.provider = provider; self.store = store }
    public func text(_ key: ProfileMessage) -> String {
        snapshot?.messages[key] ?? (key == .loading ? "Loading your profile…" : key == .retry ? "Retry" : "Your profile could not be saved. Try again.")
    }
    public func clear() {
        cancelLocationRequest()
        radiusAttempt = nil
        syncPolicy = .automatic
        debounce?.cancel(); debounce = nil; drainTask?.cancel(); drainTask = nil; generation = UUID(); userID = nil
        primaryPhoto = nil; snapshot = nil; local = nil; phase = .idle; message = nil; fieldErrors = [:]
    }
    public func load(userID: UUID) async {
        if self.userID != userID { clear(); self.userID = userID }
        guard !busy else { return }
        let epoch = generation; phase = .loading; message = nil
        defer { finish(epoch) }
        do {
            let state = try await provider.load(userID: userID)
            guard generation == epoch else { return }
            let saved = try store.read(userID: userID)
            snapshot = state
            if let saved {
                local = saved
                merge(state)
            } else {
                local = .init(userID: userID, revision: state.revision, draft: state.draft, section: state.nextSection)
            }
            try persist()
            if local?.pending != nil || local?.dirty.isEmpty == false || local?.resumeDirty == true { scheduleSave() }
        } catch { if generation == epoch { failure(error) } }
    }
    /// Persist before scheduling a request; edits made during a save remain dirty.
    public func edit(_ section: ProfileSection, deferSync: Bool = false, change: (inout ProfileDraft) -> Void) {
        guard section != .overview, var next = local else { return }
        change(&next.draft); next.dirty.insert(section)
        do {
            try store.write(next, userID: next.userID); local = next
            syncPolicy = deferSync ? .explicit : .automatic
            if deferSync { debounce?.cancel() } else { scheduleSave() }
        } catch { failure(error) }
    }
    public var hasUnsavedChanges: Bool {
        guard let local, let snapshot else { return false }
        return local.dirty.contains {
            (section == .overview || section == $0) && !equal($0, local.draft, snapshot.draft)
        }
    }

    /// Never undo an upload or another section's draft when closing an editor.
    @discardableResult public func discardSection() -> Bool {
        guard var record = local, let snapshot, record.section != .overview, record.pending == nil else { return false }
        if record.section == .location { cancelLocationRequest() }
        copy(record.section, from: snapshot.draft, to: &record.draft)
        record.dirty.remove(record.section)
        do {
            try store.write(record, userID: record.userID)
            local = record
            syncPolicy = .automatic
            dismissMessage()
            return true
        } catch { failure(error); return false }
    }

    @ObservationIgnored private var locationRequest: Task<Void, Never>?

    func cancelLocationRequest() {
        locationRequest?.cancel()
        locationRequest = nil
    }

    @discardableResult
    func requestLocation(using provider: any OnboardingLocationProviding) -> Task<Void, Never>? {
        guard section == .location, locationRequest == nil else { return nil }
        let request = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            defer {
                // A cancelled lookup may finish after a new editor opens.
                if !Task.isCancelled { self?.locationRequest = nil }
            }
            do {
                let area = try await provider.requestArea()
                guard !Task.isCancelled, self?.section == .location else { return }
                self?.edit(.location, deferSync: true) {
                    $0.location = .init(latitude: area.latitude, longitude: area.longitude,
                                        radiusMiles: $0.location?.radiusMiles ?? 16)
                }
            } catch {
                guard !Task.isCancelled, self?.section == .location else { return }
                self?.deviceFailure(error)
            }
        }
        locationRequest = request
        return request
    }

    public func select(_ section: ProfileSection) {
        if section != .location { cancelLocationRequest() }
        guard var next = local else { return }
        syncPolicy = .automatic
        next.section = section; next.resumeDirty = true
        do { try store.write(next, userID: next.userID); local = next; scheduleSave() }
        catch { failure(error) }
    }
    private func scheduleSave() {
        guard syncPolicy == .automatic else { return }
        debounce?.cancel()
        let epoch = generation
        debounce = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            guard let self, self.generation == epoch, !Task.isCancelled else { return }
            self.debounce = nil
            guard self.drainTask == nil else { return }
            self.drainTask = Task { [weak self] in
                guard let self, self.generation == epoch, !Task.isCancelled else { return }
                if self.syncPolicy == .automatic { await self.save() }
                if self.generation == epoch { self.drainTask = nil }
            }
        }
    }
    public func save() async {
        guard !busy, let actor = userID, local != nil else { return }
        let epoch = generation
        phase = .savingDraft
        defer { finish(epoch) }
        await flushDraft(actor: actor, epoch: epoch)
    }
    private func finish(_ epoch: UUID) {
        if generation == epoch, phase != .unauthorized { phase = .idle }
    }
    private func flushDraft(actor: UUID, epoch: UUID) async {
        syncPolicy = .automatic
        message = nil; fieldErrors = [:]
        do {
            while generation == epoch, !Task.isCancelled {
                guard syncPolicy == .automatic, var record = local else { return }
                if record.pending == nil {
                    if let section = ProfileSection.allCases.first(where: { record.dirty.contains($0) }) {
                        let mutation = try mutation(section, record: record)
                        record.pending = .init(payload: .section(body: try mutation.encoded(), section: section, savedDraft: record.draft))
                    } else if record.resumeDirty {
                        let mutation = ProfileMutation(expectedRevision: record.revision, change: .resume(record.section))
                        record.pending = .init(payload: .resume(body: try mutation.encoded(), section: record.section))
                    } else { return }
                    try store.write(record, userID: actor); local = record
                }
                try await sendPending(actor: actor, epoch: epoch)
            }
        } catch { if generation == epoch { await recover(error, actor: actor, epoch: epoch) } }
    }
    /// Only update radius. Never publish unrelated private draft edits.
    public func saveRadius(_ miles: Int) async throws {
        guard !busy, let actor = userID, let record = local, record.pending == nil,
              !record.dirty.contains(.location), (1...62).contains(miles) else {
            throw ScreenFailure.unavailable
        }
        let epoch = generation
        phase = .savingRadius
        defer {
            if generation == epoch, phase == .savingRadius {
                finish(epoch)
                if local?.resumeDirty == true || local?.dirty.isEmpty == false { scheduleSave() }
            }
        }
        if radiusAttempt?.radiusMiles != miles || radiusAttempt?.expectedRevision != record.revision {
            radiusAttempt = ProfileRadiusChange(expectedRevision: record.revision, radiusMiles: miles)
        }
        guard let change = radiusAttempt else { throw ScreenFailure.invalidResponse }
        do {
            let state = try await provider.saveRadius(change, userID: actor)
            guard generation == epoch else { throw CancellationError() }
            guard state.userID == actor, state.revision > record.revision,
                  state.draft.location?.radiusMiles == miles else {
                throw ScreenFailure.invalidResponse
            }
            merge(state)
            try persist()
            radiusAttempt = nil
        } catch {
            guard generation == epoch else { throw CancellationError() }
            if error as? ScreenFailure == .unauthorized { phase = .unauthorized }
            if (error as? ProfileServiceError)?.code == "revision_conflict" {
                let latest = try await provider.load(userID: actor)
                guard generation == epoch else { throw CancellationError() }
                merge(latest)
                try persist()
                radiusAttempt = nil
            }
            throw error
        }
    }
    public func publish(disclosedAvailability: Bool = false) async {
        await commit(.publishing) { record in
            let body = try ProfileMutation(expectedRevision: record.revision, change: .publish).encoded()
            return .init(payload: .section(body: body, section: nil, savedDraft: record.draft), disclosedAvailability: disclosedAvailability)
        }
    }
    public func upload(_ jpeg: Data, replacing: UUID?) async {
        await commit(.uploadingPhoto) { record in
            .init(payload: .photo(jpeg: jpeg, replacing: replacing, revision: record.revision, key: UUID()))
        }
    }
    private func commit(_ operation: Phase, prepare: (ProfileLocalDraft) throws -> ProfilePendingSave) async {
        guard !busy, let actor = userID, local != nil else { return }
        let epoch = generation
        phase = operation
        defer {
            if generation == epoch, phase == operation {
                finish(epoch)
                if message == nil, local?.pending == nil,
                   local?.dirty.isEmpty == false || local?.resumeDirty == true { scheduleSave() }
            }
        }
        await flushDraft(actor: actor, epoch: epoch)
        guard generation == epoch, phase == operation, !Task.isCancelled, message == nil,
              var record = local, record.pending == nil, record.dirty.isEmpty, !record.resumeDirty else { return }
        do {
            record.pending = try prepare(record)
            try store.write(record, userID: actor); local = record
            try await sendPending(actor: actor, epoch: epoch)
        } catch { if generation == epoch { await recover(error, actor: actor, epoch: epoch) } }
    }
    private func sendPending(actor: UUID, epoch: UUID) async throws {
        guard generation == epoch, userID == actor, let pending = local?.pending else { return }
        try Task.checkCancellation()
        var value: ProfileSnapshot
        switch pending.payload {
        case let .section(body, section, _):
            value = try await provider.submit(body, userID: actor, disclosedAvailability: section == nil && pending.disclosedAvailability == true)
        case let .resume(body, _):
            value = try await provider.submit(body, userID: actor, disclosedAvailability: false)
        case let .photo(jpeg, replacing, revision, key): value = try await provider.upload(jpeg, replacing: replacing, revision: revision, idempotencyKey: key, userID: actor)
        }
        guard generation == epoch, userID == actor else { return }
        guard value.revision > (try pending.expectedRevision()) else { throw ScreenFailure.invalidResponse }
        if value.revision < (snapshot?.revision ?? 0) { value = try await provider.load(userID: actor) }
        guard generation == epoch, userID == actor, var record = local else { return }
        switch pending.payload {
        case let .section(_, section?, saved):
            if equal(section, record.draft, saved) { record.dirty.remove(section) }
        case .section(_, nil, _):
            if !record.resumeDirty { record.section = value.nextSection }
        case let .resume(_, section):
            if record.section == section { record.resumeDirty = false }
        case .photo:
            record.draft.photoIds = value.draft.photoIds
        default: break
        }
        record.pending = nil; local = record
        merge(value); try persist()
    }
    private func merge(_ state: ProfileSnapshot) {
        guard state.userID == userID, var record = local else { snapshot = state; return }
        var merged = state.draft
        for section in record.dirty { copy(section, from: record.draft, to: &merged) }
        record.draft = merged; record.revision = state.revision
        local = record; snapshot = state
    }
    private func persist() throws { if let local { try store.write(local, userID: local.userID) } }
    private func mutation(_ section: ProfileSection, record: ProfileLocalDraft) throws -> ProfileMutation {
        let draft = record.draft
        let change: ProfileMutation.Change
        switch section {
        case .basics:
            guard let name = draft.firstName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty, let age = draft.age, (18...150).contains(age) else { throw ScreenFailure.invalidResponse }
            change = .basics(firstName: name, age: age)
        case .photosBio: change = .photosBio(photoIds: draft.photoIds, bio: draft.bio)
        case .game: change = .game(skill: draft.skill, intensity: draft.intensity, intents: draft.intents)
        case .location: change = .location(draft.location)
        case .availability: change = .availability(try draft.availability?.normalized())
        case .overview: throw ScreenFailure.invalidResponse
        }
        return .init(expectedRevision: record.revision, change: change)
    }
    private func equal(_ section: ProfileSection, _ a: ProfileDraft, _ b: ProfileDraft) -> Bool {
        var value = b; copy(section, from: a, to: &value); return value == b
    }
    private func copy(_ section: ProfileSection, from source: ProfileDraft, to target: inout ProfileDraft) {
        switch section {
        case .basics: target.firstName = source.firstName; target.age = source.age; target.sportId = source.sportId
        case .photosBio: target.photoIds = source.photoIds; target.bio = source.bio
        case .game: target.skill = source.skill; target.intensity = source.intensity; target.intents = source.intents
        case .location: target.location = source.location
        case .availability: target.availability = source.availability
        case .overview: break
        }
    }
    private func recover(_ error: Error, actor: UUID, epoch: UUID) async {
        if let service = error as? ProfileServiceError, ["revision_conflict", "invalid_input", "profile_required", "onboarding_required", "photo_limit", "photo_not_found"].contains(service.code) {
            local?.pending = nil
            do {
                try persist()
                if service.code == "revision_conflict" {
                    let latest = try await provider.load(userID: actor)
                    guard generation == epoch else { return }
                    merge(latest); try persist()
                }
            } catch { if generation == epoch { failure(error) }; return }
        }
        if generation == epoch { failure(error) }
    }
    /// Explicit user discard reloads authoritative state before replacing private unsent edits.
    public func discardLocalChanges() async {
        guard !busy, let actor = userID else { return }
        cancelLocationRequest()
        debounce?.cancel(); let epoch = generation; phase = .discarding
        defer { finish(epoch) }
        do {
            let value = try await provider.load(userID: actor)
            guard generation == epoch else { return }
            let clean = ProfileLocalDraft(userID: actor, revision: value.revision, draft: value.draft, section: value.nextSection)
            try store.write(clean, userID: actor)
            local = clean; snapshot = value; message = nil; fieldErrors = [:]
        } catch { if generation == epoch { failure(error) } }
    }
    public func dismissMessage() { message = nil; fieldErrors = [:] }
    public func deviceFailure(_ error: Error) {
        if error is CancellationError { return }
        if error as? OnboardingDeviceFailure == .denied { message = text(.locationDenied) }
        else if error as? OnboardingDeviceFailure == .invalidPhoto { message = text(.photoInvalid) }
        else { message = text(error is AvailabilityValidation ? .invalidRange : .saveFailed) }
    }
    public func photo(_ id: UUID) async throws -> Data {
        guard let actor = userID, local?.draft.photoIds.contains(id) == true else { throw ScreenFailure.unauthorized }
        let epoch = generation
        let data = try await provider.photo(id, userID: actor)
        guard generation == epoch, userID == actor else { throw CancellationError() }
        return data
    }
    private func failure(_ error: Error) {
        if error is CancellationError { return }
        if error as? ScreenFailure == .unauthorized { phase = .unauthorized; message = nil; return }
        if let error = error as? ProfileServiceError { message = error.message; fieldErrors = error.fieldErrors }
        else { message = text(error is AvailabilityValidation ? .invalidRange : .saveFailed) }
    }
}
