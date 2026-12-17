import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct ConversationHost: View {
    @Bindable var model: ConversationModel
    let image: Data?
    let inboxText: (MatchMessage) -> String
    let back: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var atEnd = true
    @State private var visibleLast: Int?

    var body: some View {
        VStack(spacing: 0) {
            ConversationHeader(header: model.presentation?.header, image: image,
                               backLabel: model.presentation?.header.backLabel ?? model.copy?[.backLabel] ?? "Back", back: back)
            if model.access == .unavailable {
                ContentUnavailableView { Label(model.copy?[.unavailable] ?? inboxText(.unavailableProfile), systemImage: "lock") }
            } else {
                if model.history == .failed {
                    Button(model.copy?[.loadFailedRetry] ?? inboxText(.retry)) { Task { await model.refresh() } }.padding()
                }
                timeline
                if let copy = model.presentation?.copy {
                    ScoutChatComposer(draft: $model.draft, canSend: model.canSend,
                        placeholder: copy[.placeholder], sendLabel: copy[.sendLabel],
                        hint: copy[model.draft.unicodeScalars.count > 2000 ? .tooLong : .photosDisabled],
                        toolsLabel: model.games?.page?[.tools], openTools: { model.games?.sheet = .tools }) {
                        Task { await model.send() }
                    }
                }
            }
        }
        .foregroundStyle(ScoutTheme.primary).background(ScoutTheme.canvas.ignoresSafeArea())
        .sheet(isPresented: Binding(get: { model.games?.sheet != nil }, set: { if !$0 { model.games?.sheet = nil } })) {
            if let tools = model.games, let page = tools.page {
                GameToolsSheet(tools: tools, page: page)
            }
        }
        .task(id: phase) {
            guard phase == .active, let tools = model.games else { return }
            while !Task.isCancelled && model.access == .active {
                await tools.perform(.list)
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
            }
        }
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled && model.access == .active {
                await model.refresh()
                if let visibleLast { await model.read(through: visibleLast) }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
    }

    private var timeline: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if model.before != nil, let copy = model.copy {
                        Button(copy[.earlierMessages]) { Task { await model.refresh(older: true) } }
                    }
                    if model.presentation == nil && model.history == .loading { ProgressView().frame(maxWidth: .infinity) }
                    if let empty = model.presentation?.emptyState, model.messages.isEmpty, model.pending == nil, model.games?.page?.games.isEmpty != false {
                        ConversationEmptyState(node: empty)
                    }
                    ForEach(Array(model.messages.enumerated()), id: \.element.sequence) { index, message in
                        if index == 0 || !Calendar.current.isDate(model.messages[index - 1].sentAt, inSameDayAs: message.sentAt) {
                            Text(Calendar.current.isDateInToday(message.sentAt) ? model.copy?[.today] ?? "" : message.sentAt.formatted(date: .abbreviated, time: .omitted))
                                .font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
                        }
                        ConversationBubble(text: message.text, direction: message.fromMe ? .outgoing : .incoming) {
                            Text(message.sentAt, style: .time)
                        }.id(message.sequence)
                    }
                    if let tools = model.games, let page = tools.page {
                        ForEach(page.games.reversed()) { game in GameCard(game: game, page: page, tools: tools) }
                        if case .failed(_, let label) = tools.state {
                            Button(page[label]) { tools.sheet = .tools }
                        }
                    }
                    if let pending = model.pending {
                        ConversationBubble(text: pending.text, direction: .outgoing) {
                            switch model.delivery {
                            case .idle: EmptyView()
                            case .sending: ProgressView()
                            case .failed:
                                Button(model.copy?[.sendFailedRetry] ?? inboxText(.retry)) { Task { await model.retry() } }
                                    .foregroundStyle(ScoutTheme.cyan).accessibilityIdentifier("chat.retry")
                            }
                        }
                    }
                    Color.clear.frame(height: 1).id("end")
                        .onAppear { atEnd = true }.onDisappear { atEnd = false; visibleLast = nil }
                        .task(id: model.messages.last?.sequence) {
                            visibleLast = model.messages.last?.sequence
                            if let visibleLast, phase == .active { await model.read(through: visibleLast) }
                        }
                }.padding(.horizontal, 16).padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("chat.history")
            .onChange(of: model.messages.last?.sequence) { old, _ in
                if atEnd || old == nil || model.messages.last?.fromMe == true { proxy.scrollTo("end", anchor: .bottom) }
            }
            .onChange(of: model.pending?.id) { _, id in if id != nil { proxy.scrollTo("end", anchor: .bottom) } }
        }
    }

}

private struct ConversationBubble<Status: View>: View {
    enum Direction { case incoming, outgoing }
    let text: String
    let direction: Direction
    @ViewBuilder let status: () -> Status
    private var outgoing: Bool { direction == .outgoing }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: text).font(ScoutTheme.font(.body)).textSelection(.enabled)
            status().font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
        }
        .padding(16).frame(maxWidth: 300, alignment: .leading)
        .background(outgoing ? ScoutTheme.selected : ScoutTheme.canvas, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(outgoing ? ScoutTheme.accentBorder : ScoutTheme.border))
        .padding(outgoing ? .leading : .trailing, 40)
        .frame(maxWidth: .infinity, alignment: outgoing ? .trailing : .leading)
    }
}

private struct ConversationHeader: View {
    let header: ConversationPresentation.Header?
    let image: Data?
    let backLabel: String
    let back: () -> Void
    private var style: ScoutComponentStyle { header?.presentation.nativeStyle ?? .init() }

    var body: some View {
        HStack(spacing: style.spacing ?? 8) {
            Button(action: back) { ScoutChatIcon(.back) }
                .accessibilityLabel(backLabel)
                .accessibilityIdentifier("chat.back")
            if let header {
                if header.showAvatar {
                    MatchAvatar(data: image, name: header.name).frame(width: 44, height: 44).clipShape(Circle())
                }
                VStack(alignment: style.alignment ?? .leading, spacing: 2) {
                    Text(header.name).font(ScoutTheme.swipeFont(size: 17, weight: .semibold)).lineLimit(2)
                    Text(header.subtitle).font(ScoutTheme.font(.caption))
                        .foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                }
                .multilineTextAlignment(style.textAlignment)
                .frame(maxWidth: .infinity, alignment: style.frameAlignment)
                if header.showSafety { ScoutChatIcon(.safety).opacity(0.45) }
            } else {
                Spacer()
            }
        }
        .foregroundStyle(style.foreground ?? ScoutTheme.primary)
        .padding(style.padding ?? EdgeInsets(top: 12, leading: 4, bottom: 12, trailing: 4))
        .background(style.background ?? .clear)
        .overlay(Rectangle().strokeBorder(style.border ?? .clear).allowsHitTesting(false))
    }
}

private struct ConversationEmptyState: View {
    let node: ConversationPresentation.Node
    var body: some View {
        PortableComponentFactory(component: node.component, style: node.presentation.nativeStyle) {
            ForEach(node.children) { ConversationEmptyState(node: $0) }
        }
    }
}
