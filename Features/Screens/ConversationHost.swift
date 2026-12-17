import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct ConversationHost: View {
    @Bindable var model: ConversationModel
    let name: String
    let image: Data?
    let back: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var atEnd = true
    @State private var visibleLast: Int?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: back) { ScoutChatIcon(.back) }
                    .accessibilityLabel("Back to Messages").accessibilityIdentifier("chat.back")
                if !model.inaccessible {
                    MatchAvatar(data: image, name: name).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(ScoutTheme.swipeFont(size: 17, weight: .semibold)).lineLimit(2)
                        Text("Your match").font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
                    }
                }
                Spacer()
                ScoutChatIcon(.safety).opacity(0.45)
            }.padding(.horizontal, 4).padding(.vertical, 12)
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
                    if model.loaded && model.messages.isEmpty && model.pending == nil {
                        Text("YOU MATCHED WITH " + name.uppercased()).foregroundStyle(ScoutTheme.mint)
                            .font(ScoutTheme.font(.caption))
                        Text("The first hello is yours.").font(ScoutTheme.swipeFont(size: 24, weight: .bold))
                        Text("Say hello or ask when they’d like to play.")
                            .font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.secondary)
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
