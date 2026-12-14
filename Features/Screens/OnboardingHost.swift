import PhotosUI
import ScoutDesignSystem
import ScoutDomain
import SwiftUI

public struct OnboardingHost: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showActivity = false
    @State private var model: OnboardingModel
    @State private var unusedAuthForm = NativeFormState()
    @State private var photoProcessing = false
    @State private var pickerPresented = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var deviceTask: Task<Void, Never>?
    private let userID: UUID
    private let location: any OnboardingLocationProviding
    private let photos: any OnboardingPhotoPreparing
    private let signOut: () async -> Void
    private let profileProvider: (any ProfileProviding)?
    private let profileStore: (any ProfileDraftStoring)?
    private let swipeProvider: (any SwipeProviding)?

    public init(userID: UUID, model: OnboardingModel, location: any OnboardingLocationProviding,
                photos: any OnboardingPhotoPreparing, swipeProvider: (any SwipeProviding)? = nil, profileProvider: (any ProfileProviding)? = nil, profileStore: (any ProfileDraftStoring)? = nil, signOut: @escaping () async -> Void) {
        self.userID = userID; self._model = State(initialValue: model)
        self.location = location; self.photos = photos; self.signOut = signOut
        self.swipeProvider = swipeProvider; self.profileProvider = profileProvider; self.profileStore = profileStore
    }
    public var body: some View {
        Group {
            if model.snapshot?.completed == true, let swipeProvider {
                if let profileProvider, let profileStore {
                    PlayerJourneyHost(userID: userID, provider: profileProvider, store: profileStore, swipe: swipeProvider,
                                      location: location, photos: photos, currentPhoto: model.form.photoData, signOut: signOut)
                } else {
                    ScoutMainTabs(userID: userID, provider: swipeProvider, currentPhoto: model.form.photoData, signOut: signOut)
                }
            } else if let snapshot = model.snapshot {
                NativeComponentFactory(node: snapshot.screen.root, form: unusedAuthForm, onboarding: model.form, actionsEnabled: !working, blockedActions: model.hasPendingPhoto ? [.submit(.savePhoto)] : [], dispatch: dispatch)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.snapshot?.currentStep)
            } else if model.isBusy || !model.hasAttemptedLoad {
                ScoutLoadingScreen(model.text(.loading))
            } else {
                ContentUnavailableView {
                    Label(model.text(.unavailableTitle), systemImage: "person.crop.circle")
                } description: { Text(model.message ?? model.text(.unavailableDetail)) }
                actions: {
                    Button(model.text(.retry)) { Task { await model.load(userID: userID) } }.disabled(model.isBusy)
                    Button(model.text(.signOut)) { Task { model.clear(); await signOut() } }
                }.background(ScoutAtmosphere())
            }
        }
        .overlay(alignment: .bottom) {
            if model.canRetryPhoto && !working && model.snapshot != nil {
                Button { Task { guard !working else { return }; await model.retryPhoto() } } label: {
                    Text(model.text(.pendingPhoto) + " · " + model.text(.retryPhoto))
                }
                    .font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.cyan)
                    .padding(12).background(ScoutTheme.canvas, in: Capsule()).padding(.bottom, 8)
            } else if showActivity && model.snapshot != nil {
                ScoutLoadingIndicator(activityTitle)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(ScoutTheme.canvas.opacity(0.95), in: Capsule())
                    .padding(.bottom, 8).allowsHitTesting(false)
                    .accessibilityIdentifier("onboarding.activity")
            }
        }
        .task(id: working) {
            showActivity = false
            guard working else { return }
            do { try await Task.sleep(for: .milliseconds(300)); try Task.checkCancellation(); showActivity = true }
            catch { }
        }
        .task(id: userID) { await model.load(userID: userID) }
        .photosPicker(isPresented: $pickerPresented, selection: $selectedPhoto, matching: .images, preferredItemEncoding: .compatible)
        .task(id: selectedPhoto) {
            guard let item = selectedPhoto else { return }
            photoProcessing = true
            defer { photoProcessing = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw OnboardingDeviceFailure.invalidPhoto }
                let jpeg = try await photos.prepare(data)
                try Task.checkCancellation()
                await model.upload(jpeg)
            } catch is CancellationError {} catch { model.deviceFailure(error) }
            selectedPhoto = nil
        }
        .onChange(of: model.unauthorized) { _, expired in
            if expired { Task { await signOut() } }
        }
        .onDisappear { deviceTask?.cancel(); deviceTask = nil; model.clear(); unusedAuthForm.clear() }
        .alert(model.text(.alertTitle), isPresented: Binding(get: { model.snapshot != nil && model.message != nil }, set: { if !$0 { model.dismissMessage() } })) {
            if model.canRetryPhoto && !working { Button(model.text(.retryPhoto)) { Task { guard !working else { return }; await model.retryPhoto() } } }
            Button(model.text(.dismiss)) { model.dismissMessage() }
        } message: {
            Text(([model.message].compactMap { $0 } + model.fieldErrors.sorted { $0.key < $1.key }.map(\.value)).joined(separator: "\n"))
        }
    }
    private var working: Bool { model.isBusy || deviceTask != nil || photoProcessing }
    private var activityTitle: String {
        if deviceTask != nil { return model.text(.locating) }
        if model.activity == .uploading { return model.text(.uploading) }
        if photoProcessing { return model.text(.preparingPhoto) }
        return model.text(model.activity == .loading ? .loading : .saving)
    }
    private func dispatch(_ action: ScreenAction) {
        switch action {
        case .native(.signOut): Task { model.clear(); await signOut() }
        case .device(.choosePhoto): pickerPresented = true
        case .device(.useLocation):
            guard deviceTask == nil else { return }
            deviceTask = Task {
                defer { deviceTask = nil }
                do {
                    let area = try await location.requestArea()
                    try Task.checkCancellation()
                    await model.submit(.saveLocation, values: .location(latitude: area.latitude, longitude: area.longitude))
                } catch is CancellationError {} catch { model.deviceFailure(error) }
            }
        case .submit(.saveBasics): Task { await model.saveBasics() }
        case .submit(.saveSport):
            guard let sport = model.form.sportID else { return }
            Task { await model.submit(.saveSport, values: .sport(sport)) }
        case .submit(.savePhoto):
            guard let photo = model.snapshot?.photoID else { return }
            Task { await model.submit(.savePhoto, values: .photo(photo)) }
        case .submit(.saveLocation): break // Coordinates originate only from a native permission result.
        case .submit(let operation): Task { await model.submit(operation) }
        default: break // Auth credentials and navigation are not part of the onboarding capability.
        }
    }
}
