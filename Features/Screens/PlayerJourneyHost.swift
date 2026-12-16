import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// After onboarding, only server profile state decides whether launch resumes setup or opens the app.
struct PlayerJourneyHost: View {
    let userID: UUID
    let swipe: any SwipeProviding
    let location: any OnboardingLocationProviding
    let photos: any OnboardingPhotoPreparing
    let currentPhoto: Data?
    let signOut: () async -> Void
    @State private var model: ProfileModel
    @State private var profilePhoto: Data?
    @State private var publication = 0
    @State private var editing = false
    @State private var initialRouteChosen = false
    init(userID: UUID, provider: any ProfileProviding, store: any ProfileDraftStoring, swipe: any SwipeProviding,
         location: any OnboardingLocationProviding, photos: any OnboardingPhotoPreparing, currentPhoto: Data?, signOut: @escaping () async -> Void) {
        self.userID = userID; self.swipe = swipe; self.location = location; self.photos = photos
        self.currentPhoto = currentPhoto; self.signOut = signOut
        _model = State(initialValue: ProfileModel(provider: provider, store: store))
    }
    private var radiusSaver: ((Int) async throws -> Void)? {
        guard model.canSwipe else { return nil }
        return { miles in try await model.saveRadius(miles) }
    }
    var body: some View {
        Group {
            if model.snapshot != nil {
                ScoutMainTabs(userID: userID, provider: swipe, currentPhoto: profilePhoto ?? currentPhoto,
                    profileEntryLabel: model.snapshot?.messages[.entryLabel], profileReady: model.canSwipe, publication: publication,
                    saveRadius: radiusSaver, openProfile: {
                        editing = true
                        Task { await model.load(userID: userID) }
                    },
                    authorizeDecision: {
                        guard model.canSwipe else { model.select(.overview); editing = true; return false }
                        return true
                    }, signOut: signOut)
                    #if DEBUG
                    .environment(model)
                    #endif
                    .accessibilityHidden(editing).allowsHitTesting(!editing)
                    .overlay {
                        if editing {
                            ProfileHost(userID: userID, model: model, location: location, photoProcessor: photos,
                                close: { editing = false }, published: { publication += 1; editing = false })
                                .background(ScoutTheme.canvas).accessibilityAddTraits(.isModal)
                        }
                    }
            } else if model.busy {
                ScoutLoadingScreen(model.text(.loading))
            } else {
                VStack(spacing: 16) {
                    Text(model.message ?? model.text(.loadFailed))
                    Button(model.text(.retry)) { Task { await model.load(userID: userID); route() } }
                    Button("Sign out") { Task { model.clear(); await signOut() } }
                }.padding(24).background(ScoutAtmosphere())
            }
        }.task(id: model.draft?.photoIds.first) {
            profilePhoto = nil
            if let id = model.draft?.photoIds.first { profilePhoto = try? await model.photo(id) }
        }.task(id: userID) { await model.load(userID: userID); route() }
            .onChange(of: model.phase == .unauthorized) { _, value in if value { Task { model.clear(); await signOut() } } }
            .onDisappear { model.clear() }
    }
    private func route() {
        guard !initialRouteChosen, let state = model.snapshot else { return }
        editing = !state.canSwipe; initialRouteChosen = true
    }
}
