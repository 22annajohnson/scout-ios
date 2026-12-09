import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
public final class OnboardingModel {
    public enum Activity: String { case loading = "Loading your setup", saving = "Saving your progress", uploading = "Uploading your photo" }
    public private(set) var activity: Activity?
    public var hasPendingPhoto: Bool { pendingUpload != nil }
    public var canRetryPhoto: Bool { pendingUpload != nil && !isBusy }
    public private(set) var snapshot: OnboardingSnapshot?
    public private(set) var isBusy = false
    public private(set) var hasAttemptedLoad = false
    public private(set) var message: String?
    public private(set) var fieldErrors: [String: String] = [:]
    public private(set) var unauthorized = false
    public let form = OnboardingFormState()
    private let provider: any OnboardingProviding
    private var accountID: UUID?
    private var generation = UUID()
    private var pendingMutation: OnboardingMutation?
    private var pendingUpload: (data: Data, revision: Int, key: UUID)?

    public init(provider: any OnboardingProviding) { self.provider = provider }

    /// Every account transition invalidates suspended work and clears private form/photo state.
    public func clear() {
        generation = UUID(); accountID = nil; snapshot = nil; pendingMutation = nil; pendingUpload = nil
        form.clear(); message = nil; fieldErrors = [:]; unauthorized = false; isBusy = false; activity = nil; hasAttemptedLoad = false
    }
    public func load(userID: UUID) async {
        if accountID != userID { clear(); accountID = userID }
        guard !isBusy else { return }
        let epoch = generation
        hasAttemptedLoad = true; isBusy = true; activity = .loading; message = nil
        defer { if generation == epoch { isBusy = false; activity = nil } }
        do {
            let value = try await provider.load(userID: userID)
            guard generation == epoch, accountID == userID else { return }
            try await accept(value, epoch: epoch)
        } catch { if generation == epoch { handle(error) } }
    }
    public func submit(_ operation: OnboardingOperation, values: OnboardingValues = .none) async {
        guard !isBusy, let state = snapshot, let userID = accountID, state.userID == userID else { return }
        guard operation != .savePhoto || pendingUpload == nil else {
            message = "Finish uploading your photo before continuing."; return
        }
        let epoch = generation
        let candidate = OnboardingMutation(expectedRevision: state.revision, action: operation, values: values)
        // A retry of the same revision/action/body retains its key, including uncertain network outcomes.
        if pendingMutation?.expectedRevision != candidate.expectedRevision || pendingMutation?.action != operation || pendingMutation?.values != values {
            pendingMutation = candidate
        }
        guard let mutation = pendingMutation else { return }
        isBusy = true; activity = .saving; message = nil; fieldErrors = [:]
        defer { if generation == epoch { isBusy = false; activity = nil } }
        do {
            let value = try await provider.submit(mutation, userID: userID)
            guard generation == epoch, accountID == userID else { return }
            pendingMutation = nil
            if operation == .back || operation == .skipPhoto {
                pendingUpload = nil; form.photoData = nil
            }
            try await accept(value, epoch: epoch)
        } catch {
            guard generation == epoch else { return }
            await reconcile(error, userID: userID, epoch: epoch)
        }
    }
    public func upload(_ jpeg: Data) async {
        guard !isBusy, let state = snapshot, state.currentStep == .photo, let userID = accountID else { return }
        let epoch = generation
        if pendingUpload?.data != jpeg || pendingUpload?.revision != state.revision {
            pendingUpload = (jpeg, state.revision, UUID())
        }
        guard let upload = pendingUpload else { return }
        isBusy = true; activity = .uploading; message = nil
        form.photoData = jpeg
        defer { if generation == epoch { isBusy = false; activity = nil } }
        do {
            let receipt = try await provider.upload(upload.data, revision: upload.revision, idempotencyKey: upload.key, userID: userID)
            guard generation == epoch else { return }
            guard receipt.userID == userID, receipt.revision > state.revision else { throw ScreenFailure.invalidResponse }
            let value = try await provider.load(userID: userID)
            guard generation == epoch else { return }
            guard value.revision >= receipt.revision else { throw ScreenFailure.invalidResponse }
            pendingUpload = nil
            try await accept(value, epoch: epoch, uploadedPhoto: (receipt.photoID, jpeg))
        } catch {
            guard generation == epoch else { return }
            await reconcile(error, userID: userID, epoch: epoch)
        }
    }
    public func retryPhoto() async {
        guard let upload = pendingUpload else { return }
        await self.upload(upload.data)
    }
    public func dismissMessage() { message = nil; fieldErrors = [:] }
    public func saveBasics() async {
        let name = form.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...80).contains(name.unicodeScalars.count), let age = Int(form.age), (18...150).contains(age) else {
            message = "Enter your first name and an age of 18 or older."; return
        }
        await submit(.saveBasics, values: .basics(firstName: name, age: age))
    }
    public func deviceFailure(_ error: Error) {
        guard accountID != nil else { return }
        switch error as? OnboardingDeviceFailure {
        case .denied: message = "Location access is off. You can allow it in Settings or skip this step."
        case .invalidPhoto: message = "Choose a photo that can be opened and is smaller than 20 MB."
        default: message = "That didn’t work. Please try again, or skip this optional step."
        }
    }
    private func accept(_ value: OnboardingSnapshot, epoch: UUID, uploadedPhoto: (id: UUID, bytes: Data)? = nil) async throws {
        guard generation == epoch, value.userID == accountID else { throw ScreenFailure.unauthorized }
        guard value.revision >= (snapshot?.revision ?? 0) else { throw ScreenFailure.invalidResponse }
        let previousPhoto = snapshot?.photoID
        snapshot = value
        form.firstName = value.firstName ?? ""; form.age = value.age.map(String.init) ?? ""
        func selectedSport(_ node: ScreenNode) -> String? {
            if case let .choice(value, _, _, _, selected, available) = node.content, selected && available { return value }
            return node.children.lazy.compactMap(selectedSport).first
        }
        form.sportID = value.sportID ?? selectedSport(value.screen.root)
        if let uploadedPhoto { form.photoData = value.photoID == uploadedPhoto.id ? uploadedPhoto.bytes : nil }
        else if previousPhoto != value.photoID { form.photoData = nil }
        if let photoID = value.photoID, form.photoData == nil {
            let image = try await provider.photo(photoID, userID: value.userID)
            guard generation == epoch, snapshot?.photoID == photoID, accountID == value.userID else { return }
            form.photoData = image
        }
    }
    private func reconcile(_ error: Error, userID: UUID, epoch: UUID) async {
        if let failure = error as? OnboardingServiceError,
           ["revision_conflict", "idempotency_conflict", "photo_superseded"].contains(failure.code) {
            if pendingUpload != nil { form.photoData = nil }
            pendingMutation = nil; pendingUpload = nil
            do {
                let current = try await provider.load(userID: userID)
                guard generation == epoch else { return }
                try await accept(current, epoch: epoch)
            } catch { if generation == epoch { handle(error) }; return }
        }
        if generation == epoch { handle(error) }
    }
    private func handle(_ error: Error) {
        if error is CancellationError { return }
        if error as? ScreenFailure == .unauthorized {
            clear(); unauthorized = true
        } else if let failure = error as? OnboardingServiceError {
            message = failure.message; fieldErrors = failure.fieldErrors
        } else { message = "Your setup couldn’t be loaded or saved. Please try again." }
    }
}
