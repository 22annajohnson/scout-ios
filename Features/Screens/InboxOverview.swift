import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct InboxOverview: View {
    let model: MatchInboxModel
    let copy: InboxOverviewCopy

    var body: some View {
        let rows = model.overviewRows
        LazyVStack(alignment: .leading, spacing: 16) {
            ForEach(rows.header) { node in
                MatchInboxFactory(node: node, model: model)
            }
            if !model.updates.isEmpty {
                Text(copy.updates.uppercased()).font(ScoutTheme.swipeFont(size: 12, weight: .bold)).tracking(1).foregroundStyle(ScoutTheme.mint)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack {
                        ForEach(model.updates) { event in
                            InboxUpdateCard(event: event, open: {
                                model.enter(event)
                                dismiss(event)
                            }, dismiss: { dismiss(event) })
                            .containerRelativeFrame(.horizontal) { width, _ in model.updates.count == 1 ? width : width * 0.84 }
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                chip(copy.all, .all)
                chip(copy.newMatches, .new)
            }
            if !rows.starters.isEmpty {
                title(copy.startChat)
                if model.filter == .all {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 12) {
                            ForEach(rows.starters, id: \.rowKey) { node in
                                if case let .row(id, name, preview, _, _, label) = node.content,
                                   let event = model.event(id) {
                                    ChatStarter(event: event, name: name, detail: preview, model: model)
                                        .accessibilityLabel(label).id(id)
                                }
                            }
                        }
                    }
                } else {
                    list(rows.starters)
                }
            } else if model.filter == .new && rows.showEmptyNew {
                Text(copy.emptyNew).foregroundStyle(ScoutTheme.secondary)
            }
            if model.filter == .all && !rows.conversations.isEmpty {
                title(copy.conversations)
                list(rows.conversations)
            }
        }
        .padding(16)
    }

    private func list(_ rows: [MatchInboxNode]) -> some View {
        ForEach(rows, id: \.rowKey) { row in MatchInboxFactory(node: row, model: model) }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(ScoutTheme.swipeFont(size: 19, weight: .bold))
    }

    private func dismiss(_ event: MatchEvent) {
        Task { await model.acknowledge(event, kind: .banner) }
    }

    private func chip(_ title: String, _ filter: MatchInboxModel.Filter) -> some View {
        let selected = model.filter == filter
        return Button { model.filter = filter } label: {
            Text(title).font(ScoutTheme.swipeFont(size: 14, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 40)
                .foregroundStyle(selected ? ScoutTheme.cyan : ScoutTheme.primary)
                .background(selected ? ScoutTheme.cyan.opacity(0.10) : ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? ScoutTheme.cyan : ScoutTheme.secondary.opacity(0.24)))
                .frame(minHeight: 44)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(filter == .all ? "inbox.all" : "inbox.new")
    }
}

private struct ChatStarter: View {
    let event: MatchEvent
    let name, detail: String
    let model: MatchInboxModel

    var body: some View {
        Button { model.enter(event) } label: {
            VStack(alignment: .leading, spacing: 6) {
                MatchAvatar(data: model.image(event), name: name).frame(width: 44, height: 44)
                Text(name).font(ScoutTheme.font(.label)).lineLimit(2)
                Text(detail).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary).lineLimit(2)
            }
            .frame(width: 126, alignment: .leading).padding(12)
            .background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain).task(id: event.photoID) { await model.photo(event) }
        .accessibilityIdentifier("matches.row.\(event.id.uuidString.lowercased())")
    }
}

private extension MatchInboxNode {
    var rowKey: String {
        if case .row(let event, _, _, _, _, _) = content { return event.uuidString }
        return id
    }
}

private struct InboxUpdateCard: View {
    let event: MatchEvent
    let open: () -> Void
    let dismiss: () -> Void

    var body: some View {
        if let copy = event.banner {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(copy.category.uppercased()).font(.caption.bold()).foregroundStyle(ScoutTheme.mint)
                    Spacer()
                    Button(action: dismiss) {
                        Image(systemName: "checkmark").font(.subheadline.bold())
                            .frame(width: 36, height: 36).background(ScoutTheme.cyan.opacity(0.10), in: Circle())
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel(copy.dismissLabel)
                }
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(copy.title).font(.headline)
                        Text(copy.detail).font(.subheadline).foregroundStyle(ScoutTheme.secondary)
                        Text(copy.openLabel).font(.subheadline.bold()).foregroundStyle(ScoutTheme.cyan)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .multilineTextAlignment(.leading).buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 16)
            .background(ScoutTheme.cyan.opacity(0.09), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(ScoutTheme.cyan.opacity(0.25)))
        }
    }
}
