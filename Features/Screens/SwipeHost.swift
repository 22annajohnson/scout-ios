import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct SwipeHost: View {
    let userID: UUID
    let model: SwipeModel
    let signOut: () async -> Void
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    var forceReduceMotion = false
    private var reduceMotion: Bool { systemReduceMotion || forceReduceMotion }
    @State private var offset = CGSize.zero
    @State private var crossedThreshold = false
    @State private var exitTask: Task<Void, Never>?
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 12) {
                Text(model.text(.title)).font(ScoutTheme.font(.headline)).frame(maxWidth: .infinity, alignment: .leading)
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
                    Text(model.text(.hint)).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
                    if let message = model.message {
                        VStack(spacing: 4) {
                            Text(message).font(ScoutTheme.font(.caption)).accessibilityIdentifier("swipe.error")
                            Button(model.text(.retry)) { Task { await model.retry() } }.disabled(model.phase == .submitting)
                        }.foregroundStyle(ScoutTheme.cyan)
                    } else if model.phase == .submitting {
                        ScoutLoadingIndicator(model.text(.saving))
                    }
                    HStack(spacing: 24) {
                        decisionButton(.pass, icon: .pass)
                        Button {} label: { ScoutSwipeIcon(.bolt).frame(width: 52, height: 52) }
                            .disabled(true).foregroundStyle(ScoutTheme.secondary.opacity(0.4)).accessibilityLabel(model.text(.boostUnavailable))
                        decisionButton(.like, icon: .like)
                    }.padding(6).frame(maxWidth: .infinity).background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 24))
                } else if model.phase == .idle || model.phase == .loading {
                    Spacer(); ScoutLoadingIndicator(model.text(.loading)); Spacer()
                } else {
                    ContentUnavailableView {
                        Label(model.text(model.phase == .failed ? .loadFailed : .emptyTitle), systemImage: "person.2")
                    } description: { Text(model.message ?? model.text(.emptyDetail)) }
                    actions: { Button(model.text(.retry)) { Task { await model.retry() } } }
                }
            }.padding(16).background(ScoutTheme.canvas).foregroundStyle(ScoutTheme.primary)
                .onChange(of: model.phase) { _, phase in
                    if case .saved(let decision) = phase, let id = model.current?.id {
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
                    } else if phase == .failed { reset() }
                }
        }
        .task(id: userID) {
            // A saved receipt can arrive while another tab owns the screen.
            if case .saved = model.phase, let id = model.current?.id { await model.finishExit(candidateID: id) }
            if model.phase == .idle { await model.load(userID: userID) }
        }
        .onChange(of: model.unauthorized) { _, expired in if expired { Task { model.clear(); await signOut() } } }
        .onDisappear {
            exitTask?.cancel()
            // A receipt is already saved; returning to the tab must not trap the exit state.
            if case .saved = model.phase, let id = model.current?.id { Task { await model.finishExit(candidateID: id) } }
            offset = .zero
        }
    }
    private var isExiting: Bool { if case .saved = model.phase { return true }; return false }
    private func card(_ candidate: SwipeCandidate, width: CGFloat) -> some View {
        let style = candidate.root.presentation.nativeStyle
        return ScrollView(.vertical) {
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 16) {
                ForEach(candidate.root.children) { node in
                    if case .gallery = node.content {
                        SwipeComponentFactory(node: node, candidateID: candidate.id, model: model, swipeChanged: { value in updateDrag(value, width: width) }, swipeEnded: { endDrag($0, velocity: $1, cancelled: $2, width: width) })
                    } else {
                        SwipeComponentFactory(node: node, candidateID: candidate.id, model: model)
                        .overlay { SwipePanSurface(enabled: model.canDecide, changed: { value in
                            updateDrag(value, width: width)
                        }, ended: { endDrag($0, velocity: $1, cancelled: $2, width: width) }).accessibilityHidden(true) }
                    }
                }
            }.padding(style.padding ?? EdgeInsets()).foregroundStyle(style.foreground ?? ScoutTheme.primary).tint(style.accent ?? ScoutTheme.mint).background(style.background ?? ScoutTheme.canvas)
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
    private func decisionButton(_ decision: SwipeDecision, icon: ScoutSwipeIcon.Kind) -> some View {
        Button { commit(decision) } label: { ScoutSwipeIcon(icon).frame(width: 52, height: 52) }
            .foregroundStyle(decision == .like ? ScoutTheme.mint : ScoutTheme.primary)
            .disabled(!model.canDecide).accessibilityLabel(model.text(decision == .like ? .like : .pass))
            .accessibilityIdentifier("swipe." + decision.rawValue)
    }
    private func commit(_ decision: SwipeDecision) {
        guard model.canDecide else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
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
    @State private var selected = Tab.swipe
    @State private var model: SwipeModel
    public init(userID: UUID, provider: any SwipeProviding, forceReduceMotion: Bool = false, signOut: @escaping () async -> Void) {
        self.userID = userID; self.signOut = signOut; self.forceReduceMotion = forceReduceMotion; _model = State(initialValue: SwipeModel(provider: provider))
    }
    public var body: some View {
        VStack(spacing: 0) {
            if selected == .swipe { SwipeHost(userID: userID, model: model, signOut: signOut, forceReduceMotion: forceReduceMotion) }
            else {
                ContentUnavailableView(selected.rawValue, systemImage: selected == .profile ? "person.crop.circle" : "clock", description: Text("This part of Scout is coming next."))
                if selected == .profile { Button("Sign out") { Task { model.clear(); await signOut() } }.padding() }
            }
            HStack(spacing: 4) {
                ForEach(Tab.allCases, id: \.self) { tab in
                    Button { selected = tab } label: {
                        ScoutSwipeIcon(tab.icon).frame(maxWidth: .infinity).frame(height: 48)
                            .background(selected == tab ? ScoutTheme.mint : .clear, in: RoundedRectangle(cornerRadius: 16))
                    }.foregroundStyle(selected == tab ? ScoutTheme.inverse : ScoutTheme.secondary)
                        .accessibilityLabel(tab.rawValue).accessibilityAddTraits(selected == tab ? .isSelected : [])
                        .accessibilityIdentifier("tab." + tab.rawValue.lowercased())
                }
            }.padding(8).background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 24)).padding(.horizontal, 16).padding(.bottom, 8)
        }.background(ScoutTheme.canvas).foregroundStyle(ScoutTheme.primary)
            .onDisappear { model.clear() }
    }
}
