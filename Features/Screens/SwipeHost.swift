import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct SwipeHost: View {
    let userID: UUID
    let model: SwipeModel
    let signOut: () async -> Void
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    var navigationClearance: CGFloat = 216
    var forceReduceMotion = false
    var authorizeDecision: () -> Bool = { true }
    var saveRadius: ((Int) async throws -> Void)?
    var preferences: (() -> Void)?
    private var showsSearchControls: Bool {
        model.displayedPhase == .ready && model.current == nil && model.outbox.isEmpty
    }
    private var reduceMotion: Bool { systemReduceMotion || forceReduceMotion }
    @State private var offset = CGSize.zero
    @State private var crossedThreshold = false
    @State private var exitTask: Task<Void, Never>?
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 12) {
                if model.current != nil, let message = model.message ?? (model.outbox.count >= SwipePendingSnapshot.limit ? model.text(.queueStorageFailed) : nil) {
                    VStack(spacing: 4) {
                        Text(message).font(ScoutTheme.font(.caption)).accessibilityIdentifier("swipe.error")
                        Button(model.text(.retry)) { Task { await model.retry() } }.disabled(model.sending)
                    }.foregroundStyle(ScoutTheme.cyan).padding(12)
                }
                if model.restoredMatchNotice { Text(model.text(.matchConfirmed)).font(ScoutTheme.font(.headline)) }
                if let problem = model.outboxMessage {
                    VStack(spacing: 4) {
                        Text(problem).font(ScoutTheme.font(.caption)).accessibilityIdentifier("swipe.pending.error")
                        Button(model.text(.retryPending)) { if authorizeDecision() { Task { await model.retry() } } }.disabled(model.sending)
                        if model.canDiscardPending { Button(model.text(.discardPending)) { model.discardRejectedDecision() } }
                    }.foregroundStyle(ScoutTheme.cyan).padding(8)
                }
                if showsSearchControls, let preferences {
                    HStack {
                        if let miles = model.previousMiles, let saveRadius {
                            Button("Restore \(miles) mi") { Task { await model.changeRadius(miles: miles, save: saveRadius) } }
                                .foregroundStyle(ScoutTheme.cyan).frame(minHeight: 44)
                                .disabled(model.savingRadius)
                        } else if let miles = model.savedMiles {
                            Text("\(miles) mi").foregroundStyle(ScoutTheme.secondary)
                        }
                        Spacer()
                        Button(action: preferences) {
                            Label("Preferences", systemImage: "slider.horizontal.3")
                                .frame(minHeight: 44)
                        }
                    }.font(ScoutTheme.font(.label)).disabled(model.phase != .ready)
                }
                if showsSearchControls, let error = model.radiusError {
                    Text(error).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.primary)
                }
                if let candidate = model.current {
                    card(candidate, width: geometry.size.width)
                        .offset(x: reduceMotion ? 0 : offset.width, y: reduceMotion ? 0 : offset.height * 0.08)
                        .rotationEffect(.degrees(reduceMotion ? 0 : Double(offset.width / geometry.size.width) * 8))
                        .opacity(reduceMotion && isExiting ? 0 : 1)
                        .animation(.easeOut(duration: 0.15), value: reduceMotion && isExiting)
                        .background {
                            GeometryReader { viewport in
                                if model.candidates.count > 1 {
                                    let next = model.candidates[1]
                                    ScrollView {
                                        SwipeComponentFactory(node: next.root, candidateID: next.id, model: model)
                                    }
                                    .frame(width: viewport.size.width, height: viewport.size.height)
                                    .scrollDisabled(true).clipShape(RoundedRectangle(cornerRadius: 34))
                                    .scaleEffect(reduceMotion ? 1 : 0.98 + 0.02 * SwipeGesturePolicy.progress(x: offset.width, width: geometry.size.width))
                                } else {
                                    RoundedRectangle(cornerRadius: 34).fill(ScoutTheme.panel)
                                }
                            }.allowsHitTesting(false).accessibilityHidden(true)
                        }.clipped()
                } else if model.displayedPhase == .idle || model.displayedPhase == .loading {
                    ScoutLoadingIndicator(model.text(.loading))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("swipe.searching")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if showsSearchControls, let maximum = model.expansionMiles, let saveRadius {
                    ScrollView {
                        SwipeRadiusOffer(current: model.savedMiles, maximum: maximum, accept: { miles in
                            Task { await model.changeRadius(miles: miles, save: saveRadius) }
                        }, decline: model.declineExpansion)
                        .disabled(model.savingRadius)
                        .padding(.bottom, navigationClearance)
                    }
                } else {
                    ContentUnavailableView {
                        Label(model.text(model.displayedPhase == .failed ? .loadFailed : model.outbox.isEmpty ? .emptyTitle : .pendingSaves), systemImage: "person.2").accessibilityIdentifier("swipe.empty.title")
                    } description: { Text(model.message ?? model.text(model.outbox.isEmpty ? .emptyDetail : .pendingSaves)) }
                    actions: { SwipeRetryButton(model: model) }
                }
            }.padding(.horizontal, 16).padding(.top, 16).background(ScoutTheme.canvas).foregroundStyle(ScoutTheme.primary)
                .onChange(of: model.phase) { _, phase in
                    if case .exiting(let decision) = phase, let id = model.current?.id {
                        exitTask?.cancel()
                        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeIn(duration: 0.25)) {
                            offset = CGSize(width: geometry.size.width * (decision == .like ? 1.3 : -1.3), height: 0)
                        }
                        exitTask = Task {
                            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 160 : 260)); try Task.checkCancellation() }
                            catch { return }
                            await model.finishExit(candidateID: id)
                            offset = .zero; crossedThreshold = false
                        }
                    } else if phase == .failed || model.needsProfile { exitTask?.cancel(); reset() }
                }
        }
        .task(id: userID) {
            // A locally durable decision may finish animating while another tab owns the screen.
            if case .exiting = model.phase, let id = model.current?.id { await model.finishExit(candidateID: id) }
            if model.phase == .idle { await model.load(userID: userID) }
        }
        .onDisappear {
            exitTask?.cancel()
            // The decision is durable locally; returning must not trap the exit state.
            if case .exiting = model.phase, let id = model.current?.id { Task { await model.finishExit(candidateID: id) } }
            offset = .zero
        }
    }
    private var isExiting: Bool { if case .exiting = model.phase { return true }; return false }
    private func card(_ candidate: SwipeCandidate, width: CGFloat) -> some View {
        let style = candidate.root.presentation.nativeStyle
        return ScrollView(.vertical) {
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 16) {
                ForEach(candidate.root.children) { node in
                    SwipeComponentFactory(node: node, candidateID: candidate.id, model: model,
                        swipeChanged: { updateDrag($0, width: width) },
                        swipeEnded: { endDrag($0, velocity: $1, cancelled: $2, width: width) })
                }
                Text(model.text(.hint)).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary).padding(.horizontal, 12)
                Color.clear.frame(height: navigationClearance).accessibilityHidden(true)
            }.background(SwipeScrollBoundary().allowsHitTesting(false).accessibilityHidden(true))
                .padding(style.padding ?? EdgeInsets()).foregroundStyle(style.foreground ?? ScoutTheme.primary).tint(style.accent ?? ScoutTheme.mint).background(style.background ?? ScoutTheme.canvas)
        }.scrollIndicators(.hidden).id(candidate.id)
            .clipShape(RoundedRectangle(cornerRadius: 34))
            .overlay(RoundedRectangle(cornerRadius: 34).stroke(ScoutTheme.border, lineWidth: 1))
            .overlay(alignment: offset.width < 0 ? .topTrailing : .topLeading) {
                if offset.width != 0 {
                    Text(model.text(offset.width < 0 ? .passFeedback : .likeFeedback))
                        .font(ScoutTheme.swipeFont(size: 24, weight: .bold)).padding(12)
                        .foregroundStyle(offset.width < 0 ? ScoutTheme.primary : ScoutTheme.mint)
                        .background(ScoutTheme.canvas.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
                        .opacity(SwipeGesturePolicy.progress(x: offset.width, width: width)).padding(24)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }.accessibilityIdentifier("swipe.card").accessibilityValue(candidate.id.uuidString.lowercased())
    }
    private func updateDrag(_ value: CGSize, width: CGFloat) {
        offset = value
        let reached = SwipeGesturePolicy.progress(x: value.width, width: width) >= 1
        if reached && !crossedThreshold { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
        crossedThreshold = reached
    }
    private func endDrag(_ value: CGSize, velocity: CGFloat, cancelled: Bool, width: CGFloat) {
        guard !cancelled, let decision = SwipeGesturePolicy.decision(x: value.width, y: value.height, velocityX: velocity, width: width) else { reset(); return }
        commit(decision)
    }
    private func commit(_ decision: SwipeDecision) {
        guard model.canDecide else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard authorizeDecision() else { reset(); return }
        Task { await model.decide(decision) }
    }
    private func reset() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.78)) { offset = .zero }
        crossedThreshold = false
    }
}

public struct ScoutMainTabs: View {
    enum Tab: String, CaseIterable { case feed = "Feed", messages = "Messages", swipe = "Swipe", discover = "Discover", profile = "Profile"
        var icon: ScoutSwipeIcon.Kind {
            switch self { case .feed: .feed; case .messages: .messages; case .swipe: .swipe; case .discover: .discover; case .profile: .profile }
        }
    }
    let userID: UUID
    let signOut: () async -> Void
    let forceReduceMotion: Bool
    let currentPhoto: Data?
    let saveRadius: ((Int) async throws -> Void)?
    let publication: Int
    let profileReady: Bool?
    let profileEntryLabel: String?
    let openProfile: (() -> Void)?
    let authorizeDecision: () -> Bool
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var expanded = false
    @State private var selected = Tab.swipe
    @State private var model: SwipeModel
    @State private var inbox: MatchInboxModel?
    public init(userID: UUID, provider: any SwipeProviding, forceReduceMotion: Bool = false, currentPhoto: Data? = nil, profileEntryLabel: String? = nil, profileReady: Bool? = nil, publication: Int = 0, saveRadius: ((Int) async throws -> Void)? = nil, openProfile: (() -> Void)? = nil, authorizeDecision: @escaping () -> Bool = { true }, signOut: @escaping () async -> Void) {
        self.saveRadius = saveRadius
        self.publication = publication
        self.profileReady = profileReady
        self.profileEntryLabel = profileEntryLabel; self.openProfile = openProfile; self.authorizeDecision = authorizeDecision
        self.userID = userID; self.signOut = signOut; self.currentPhoto = currentPhoto; self.forceReduceMotion = forceReduceMotion; _model = State(initialValue: SwipeModel(provider: provider))
        _inbox = State(initialValue: (provider as? any MatchInboxProviding).map { MatchInboxModel(provider: $0) })
    }
    public var body: some View {
        GeometryReader { geometry in
            if let inbox, let route = inbox.thread {
                ConversationHost(model: route.model, image: inbox.image(route.event), inboxText: inbox.text) {
                    inbox.leaveThread()
                }
                .id(route.event.matchID)
                .onChange(of: route.model.access) { _, access in
                    if access == .expired { Task { inbox.clear(); model.clear(); await signOut() } }
                }
            } else {
                ZStack(alignment: .bottom) {
                    Group {
                        if selected == .swipe {
                            SwipeHost(userID: userID, model: model, signOut: signOut, navigationClearance: geometry.size.width - 32 < 376 ? 280 : 216, forceReduceMotion: forceReduceMotion, authorizeDecision: authorizeDecision, saveRadius: saveRadius, preferences: openProfile)
                        } else if selected == .messages, let inbox {
                            MatchInboxHost(model: inbox, userID: userID)
                        } else if selected == .profile, let openProfile, let profileEntryLabel {
                            VStack(spacing: 20) {
                                #if DEBUG
                                DebugAccountBox(userID: userID)
                                #endif
                                Button(profileEntryLabel, action: openProfile).buttonStyle(ScoutPrimaryButtonStyle())
                                Button("Sign out") { Task { model.clear(); await signOut() } }
                            }.padding(24).padding(.bottom, 88)
                        } else {
                            VStack {
                                ContentUnavailableView(selected.rawValue, systemImage: selected == .profile ? "person.crop.circle" : "clock", description: Text("This part of Scout is coming next."))
                                if selected == .profile { Button("Sign out") { Task { model.clear(); await signOut() } }.padding() }
                            }.padding(.bottom, 88)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea(edges: .bottom)
                    ScoutFloatingNavigation(selected: $selected, expanded: $expanded, width: geometry.size.width - 32,
                                            reduceMotion: systemReduceMotion || forceReduceMotion, model: model, hasUnread: inbox?.hasUnread == true) { decision in
                        guard model.canDecide, authorizeDecision() else { return }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        Task { await model.decide(decision) }
                    }.padding(.bottom, 2)
                }
            }
        }.background(ScoutTheme.canvas).foregroundStyle(ScoutTheme.primary)
            .overlay(alignment: .top) {
                if scenePhase == .active, model.confirmedMatch == nil, let inbox,
                   let invite = inbox.proposals.first(where: { $0.id == inbox.proposalBanner }) {
                    ProposalNotice(invite: invite, dismissLabel: inbox.pages.first?.overview?.dismissLabel ?? "Dismiss", open: {
                        inbox.leaveThread()
                        selected = .messages
                        inbox.enter(invite.event)
                    }, dismiss: { inbox.proposalBanner = nil })
                    .padding(.horizontal, 16)
                    .accessibilityIdentifier("inbox.proposalBanner")
                    .task(id: invite.id) {
                        do { try await Task.sleep(for: .seconds(5)) } catch { return }
                        if inbox.proposalBanner == invite.id { inbox.proposalBanner = nil }
                    }
                } else if scenePhase == .active, model.confirmedMatch == nil, let inbox, let notice = inbox.incoming {
                    IncomingMessageBanner(inbox: inbox, notice: notice) {
                        inbox.dismissIncoming()
                        inbox.leaveThread()
                        selected = .messages
                        inbox.enter(notice.event)
                    }
                    .padding(.horizontal, 16).accessibilityIdentifier("inbox.messageBanner")
                    .task(id: notice.message.clientMessageID) {
                        do { try await Task.sleep(for: .seconds(5)) } catch { return }
                        if inbox.incoming == notice { inbox.dismissIncoming() }
                    }
                } else if model.confirmedMatch == nil, let inbox, inbox.thread == nil,
                   selected != .messages || inbox.pages.first?.overview == nil, let event = inbox.banner {
                    NewMatchBanner(event: event, open: {
                        selected = .messages
                        Task { await inbox.acknowledge(event, kind: .banner); await inbox.open(event) }
                    }, dismiss: { Task { await inbox.acknowledge(event, kind: .banner) } })
                }
            }
            .task(id: scenePhase == .active ? userID : nil) {
                guard !Task.isCancelled, let inbox else { return }
                guard scenePhase == .active else { inbox.stopListening(); return }
                inbox.startForeground(userID: userID)
                while !Task.isCancelled {
                    model.resumePending()
                    await inbox.refresh(userID: userID)
                    do { try await Task.sleep(for: .seconds(10)) } catch { return }
                }
            }
            .onChange(of: inbox?.unauthorized) { _, expired in
                if expired == true { Task { inbox?.clear(); model.clear(); await signOut() } }
            }
            .allowsHitTesting(model.confirmedMatch == nil)
            .overlay {
                if let match = model.confirmedMatch {
                    SwipeMatchFactory(node: match.candidate.matchPresentation, candidateID: match.candidate.id,
                        model: model, currentPhoto: currentPhoto, dismiss: model.dismissMatch,
                        animateEntrance: !forceReduceMotion, directChat: inbox?.supportsChat == true, openMessages: {
                            model.dismissMatch()
                            selected = .messages
                            inbox?.enter(match.event)
                        })
                        .id(match.id)
                        .background(ScoutTheme.canvas.ignoresSafeArea())
                        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityIdentifier("swipe.match")
                        .transition(.opacity)
                }
            }
            .animation(systemReduceMotion || forceReduceMotion ? nil : .easeOut(duration: 0.2), value: model.confirmedMatch?.id)
            .onChange(of: model.needsProfile) { _, required in if required { openProfile?() } }
            .onChange(of: publication) { _, _ in
                if !model.needsProfile { Task { await model.refreshPreferences(userID: userID) } }
            }
            .onChange(of: profileReady) { _, ready in if ready == true, model.needsProfile { Task { await model.retry() } } }
            .onChange(of: model.unauthorized) { _, expired in if expired { Task { model.clear(); await signOut() } } }
            .onChange(of: scenePhase) { _, phase in if phase == .active { model.resumePending() } }
            .onDisappear { inbox?.clear(); model.clear() }
    }
}

private struct SwipeRetryButton: View {
    let model: SwipeModel
    @State private var showProgress = false

    var body: some View {
        Button {
            Task { await model.retry() }
        } label: {
            Text(model.text(.retry))
                .opacity(showProgress ? 0 : 1)
                .frame(minWidth: 44, minHeight: 44)
                .overlay {
                    if showProgress {
                        ProgressView().controlSize(.small).tint(ScoutTheme.mint)
                    }
                }
        }
        .accessibilityIdentifier("swipe.reload")
        .accessibilityLabel(showProgress ? model.text(.loading) : model.text(.retry))
        .allowsHitTesting(model.retryPhase == nil)
        .task(id: model.retryPhase) {
            showProgress = false
            guard model.retryPhase != nil else { return }
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard !Task.isCancelled, model.retryPhase != nil else { return }
            showProgress = true
        }
    }
}

#if DEBUG
private struct DebugAccountBox: View {
    let userID: UUID
    @Environment(AuthenticationModel.self) private var authentication: AuthenticationModel?
    @Environment(ProfileModel.self) private var profile: ProfileModel?
    @State private var email: String?

    var body: some View {
        if let authentication, let snapshot = profile?.snapshot, snapshot.userID == userID,
           authentication.verifiedUserID == userID {
            VStack(alignment: .leading, spacing: 8) {
                Label("DEV ACCOUNT", systemImage: "hammer.fill")
                    .font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.cyan)
                Text(snapshot.draft.firstName ?? "Name unavailable")
                    .font(ScoutTheme.font(.headline)).foregroundStyle(ScoutTheme.primary)
                Text(email ?? "Email unavailable")
                    .font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 16))
            .privacySensitive()
            .task(id: userID) {
                let current = await authentication.accountEmail(for: userID)
                if !Task.isCancelled { email = current }
            }
        }
    }
}
#endif
