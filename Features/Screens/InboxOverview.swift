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
                            NewMatchBanner(event: event, open: {
                                model.enter(event)
                                dismiss(event)
                            }, dismiss: { dismiss(event) }, inline: true)
                            .containerRelativeFrame(.horizontal) { width, _ in model.updates.count == 1 ? width : width * 0.9 }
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
                .foregroundStyle(selected ? ScoutTheme.canvas : ScoutTheme.primary)
                .background(selected ? ScoutTheme.mint : ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 14)).frame(minHeight: 44)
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
