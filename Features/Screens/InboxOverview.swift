import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct InboxOverview: View {
    let model: MatchInboxModel
    let copy: InboxOverviewCopy

    var body: some View {
        let rows = model.overviewRows
        let root = model.pages.first?.root.presentation.nativeStyle ?? .init()
        LazyVStack(alignment: root.alignment ?? .leading, spacing: root.spacing ?? 16) {
            ForEach(rows.header) { node in
                MatchInboxFactory(node: node, model: model)
            }
            if !model.updates.isEmpty || !model.proposals.isEmpty {
                let style = InboxStyle(copy, .updatesHeading)
                Text(copy.updates).font(style.title(ScoutTheme.swipeFont(size: 12, weight: .bold)))
                    .tracking(1).foregroundStyle(style.tokens.foreground ?? ScoutTheme.mint)
                    .padding(style.tokens.padding ?? EdgeInsets())
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack {
                        ForEach(model.proposals) { invite in
                            ProposalNotice(invite: invite, open: { model.enter(invite.event) },
                                           dismiss: { model.dismissProposal(invite.id) })
                                .containerRelativeFrame(.horizontal) { width, _ in model.proposals.count + model.updates.count == 1 ? width : width * 0.84 }
                        }
                        ForEach(model.updates) { event in
                            InboxUpdateCard(style: InboxStyle(copy, .updateCard), event: event, open: {
                                model.enter(event)
                                dismiss(event)
                            }, dismiss: { dismiss(event) })
                            .containerRelativeFrame(.horizontal) { width, _ in model.updates.count + model.proposals.count == 1 ? width : width * 0.84 }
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
        .padding(root.padding ?? EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
        .background(root.background ?? .clear)
    }

    private func list(_ rows: [MatchInboxNode]) -> some View {
        ForEach(rows, id: \.rowKey) { row in MatchInboxFactory(node: row, model: model) }
    }

    private func title(_ text: String) -> some View {
        let style = InboxStyle(copy, .sectionHeading)
        return Text(text).font(style.title(ScoutTheme.swipeFont(size: 19, weight: .bold)))
            .foregroundStyle(style.tokens.foreground ?? ScoutTheme.primary)
            .padding(style.tokens.padding ?? EdgeInsets())
    }

    private func dismiss(_ event: MatchEvent) {
        Task { await model.acknowledge(event, kind: .banner) }
    }

    private func chip(_ title: String, _ filter: MatchInboxModel.Filter) -> some View {
        let selected = model.filter == filter
        let style = InboxStyle(copy, selected ? .selectedFilter : .filter)
        return Button { model.filter = filter } label: {
            Text(title).font(style.title(ScoutTheme.swipeFont(size: 14, weight: .semibold)))
                .padding(style.tokens.padding ?? EdgeInsets()).frame(maxWidth: .infinity, minHeight: 40)
                .foregroundStyle(style.tokens.foreground ?? (selected ? ScoutTheme.cyan : ScoutTheme.primary))
                .background(style.tokens.background ?? (selected ? ScoutTheme.cyan.opacity(0.10) : ScoutTheme.panel), in: style.shape(14))
                .overlay(style.shape(14).stroke(selected ? (style.tokens.foreground ?? ScoutTheme.cyan) : ScoutTheme.secondary.opacity(0.24)))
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
        let style = InboxStyle(model.pages.first?.overview, .starter)
        Button { model.enter(event) } label: {
            VStack(alignment: .leading, spacing: style.tokens.spacing ?? 6) {
                MatchAvatar(data: model.image(event), name: name).frame(width: 44, height: 44)
                Text(name).font(style.title(ScoutTheme.font(.label))).foregroundStyle(style.tokens.foreground ?? ScoutTheme.primary).lineLimit(2)
                Text(detail).font(style.detail(ScoutTheme.font(.caption))).foregroundStyle(style.tokens.secondaryForeground ?? ScoutTheme.secondary).lineLimit(2)
            }
            .frame(width: 126, alignment: .leading).padding(style.tokens.padding ?? EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            .background(style.tokens.background ?? ScoutTheme.panel, in: style.shape(18))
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
    let style: InboxStyle
    let event: MatchEvent
    let open: () -> Void
    let dismiss: () -> Void

    var body: some View {
        if let copy = event.banner {
            VStack(alignment: .leading, spacing: style.tokens.spacing ?? 5) {
                HStack {
                    Text(copy.category).font(.caption.bold()).foregroundStyle(style.tokens.accent ?? ScoutTheme.mint)
                    Spacer()
                    Button(action: dismiss) {
                        Image(systemName: "checkmark").font(.subheadline.bold())
                            .frame(width: 36, height: 36).background((style.tokens.accent ?? ScoutTheme.cyan).opacity(0.10), in: Circle())
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel(copy.dismissLabel)
                }
                Button(action: open) {
                    VStack(alignment: .leading, spacing: style.tokens.spacing ?? 6) {
                        Text(copy.title).font(style.title(.headline)).foregroundStyle(style.tokens.foreground ?? ScoutTheme.primary)
                        Text(copy.detail).font(style.detail(.subheadline)).foregroundStyle(style.tokens.secondaryForeground ?? ScoutTheme.secondary)
                        Text(copy.openLabel).font(.subheadline.bold()).foregroundStyle(style.tokens.accent ?? ScoutTheme.cyan)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .multilineTextAlignment(.leading).buttonStyle(.plain)
            .padding(style.tokens.padding ?? EdgeInsets(top: 6, leading: 16, bottom: 16, trailing: 16))
            .background(style.tokens.background ?? ScoutTheme.cyan.opacity(0.09), in: style.shape(20))
            .overlay(style.shape(20).stroke((style.tokens.accent ?? ScoutTheme.cyan).opacity(0.25)))
        }
    }
}

struct ProposalNotice: View {
    let invite: MatchInboxModel.Proposal
    let open, dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Image(systemName: "calendar.badge.plus").foregroundStyle(ScoutTheme.mint)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Game proposal").font(.caption.bold()).foregroundStyle(ScoutTheme.mint)
                        Text(invite.name).font(.headline)
                        Text(invite.start.formatted(date: .abbreviated, time: .shortened)).font(.subheadline)
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }
            Button(action: dismiss) {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }.accessibilityLabel("Dismiss")
        }
        .buttonStyle(.plain).foregroundStyle(ScoutTheme.primary)
        .padding(12).background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(ScoutTheme.mint.opacity(0.55)))
    }
}
