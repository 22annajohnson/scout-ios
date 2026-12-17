import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct ConversationHost: View {
    @Bindable var model: ConversationModel
    let image: Data?
    let back: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var atEnd = true
    @State private var visibleLast: Int?

    var body: some View {
        VStack(spacing: 0) {
            ConversationHeader(header: model.presentation?.header, image: image, back: back)
            if model.inaccessible {
                ContentUnavailableView("Conversation unavailable", systemImage: "lock")
            } else {
                if model.loadFailed {
                    Button("Couldn’t load messages. Retry") { Task { await model.refresh() } }.padding()
                }
                timeline
                if model.loaded {
                    ScoutChatComposer(draft: $model.draft, canSend: model.canSend) {
                        Task { await model.send() }
                    }
                }
            }
        }
        .foregroundStyle(ScoutTheme.primary).background(ScoutTheme.canvas.ignoresSafeArea())
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled && !model.inaccessible && !model.unauthorized {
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
                    if model.before != nil {
                        Button("Earlier messages") { Task { await model.refresh(older: true) } }
                    }
                    if !model.loaded && model.loading { ProgressView().frame(maxWidth: .infinity) }
                    if let empty = model.presentation?.emptyState, model.messages.isEmpty, model.pending == nil {
                        ConversationEmptyState(node: empty)
                    }
                    ForEach(Array(model.messages.enumerated()), id: \.element.sequence) { index, message in
                        if index == 0 || !Calendar.current.isDate(model.messages[index - 1].sentAt, inSameDayAs: message.sentAt) {
                            Text(Calendar.current.isDateInToday(message.sentAt) ? "TODAY" : message.sentAt.formatted(date: .abbreviated, time: .omitted))
                                .font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
                        }
                        bubble(message.text, outgoing: message.fromMe) {
                            Text(message.sentAt, style: .time)
                        }.id(message.sequence)
                    }
                    if let pending = model.pending {
                        bubble(pending.text, outgoing: true) {
                            if model.sending { ProgressView() }
                            else {
                                Button("Send failed · Retry") { Task { await model.send(retry: true) } }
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

    private func bubble<Status: View>(_ text: String, outgoing: Bool, @ViewBuilder status: () -> Status) -> some View {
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
    let back: () -> Void
    private var style: ScoutComponentStyle { header?.presentation.nativeStyle ?? .init() }

    var body: some View {
        HStack(spacing: style.spacing ?? 8) {
            Button(action: back) { ScoutChatIcon(.back) }
                .accessibilityLabel(header?.backLabel ?? "Back to Messages")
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
