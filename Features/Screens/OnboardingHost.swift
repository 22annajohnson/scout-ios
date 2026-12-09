import PhotosUI
import ScoutDesignSystem
import ScoutDomain
import SwiftUI

public struct OnboardingHost: View {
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

    public init(userID: UUID, model: OnboardingModel, location: any OnboardingLocationProviding,
                photos: any OnboardingPhotoPreparing, signOut: @escaping () async -> Void) {
        self.userID = userID; self._model = State(initialValue: model)
        self.location = location; self.photos = photos; self.signOut = signOut
    }
    public var body: some View {
        Group {
            if let snapshot = model.snapshot {
                NativeComponentFactory(node: snapshot.screen.root, form: unusedAuthForm, onboarding: model.form, dispatch: dispatch)
                    .disabled(model.isBusy || deviceTask != nil || photoProcessing)
            } else {
                ContentUnavailableView {
                    Label(model.isBusy ? "Loading your setup…" : "Your setup is unavailable", systemImage: "person.crop.circle")
                } description: { Text(model.message ?? "Your progress will appear here once it is loaded.") }
                actions: {
                    Button("Try again") { Task { await model.load(userID: userID) } }.disabled(model.isBusy)
                    Button("Sign out") { Task { model.clear(); await signOut() } }
                }.background(ScoutAtmosphere())
            }
        }
        .overlay { if model.isBusy || deviceTask != nil || photoProcessing { ProgressView("Please wait…").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) } }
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
        .alert("Scout", isPresented: Binding(get: { model.snapshot != nil && model.message != nil }, set: { if !$0 { model.dismissMessage() } })) {
            Button("OK") { model.dismissMessage() }
        } message: {
            Text(([model.message].compactMap { $0 } + model.fieldErrors.sorted { $0.key < $1.key }.map(\.value)).joined(separator: "\n"))
        }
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
