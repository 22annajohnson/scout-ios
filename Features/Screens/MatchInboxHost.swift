import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct MatchInboxHost: View {
    let model: MatchInboxModel
    let userID: UUID
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
                    if let overview = model.pages.first?.overview {
                        InboxOverview(model: model, copy: overview)
                    } else {
                        ForEach(Array(model.pages.enumerated()), id: \.offset) { _, page in
                            MatchInboxFactory(node: page.root, model: model)
                        }
                    }
                    if model.pages.isEmpty && model.loading { ProgressView(model.text(.loading)).padding(24) }
                    if let message = model.message {
                        Text(message).foregroundStyle(ScoutTheme.secondary)
                        Button(model.text(.retry)) { Task { await model.refresh(userID: userID) } }.disabled(model.loading)
                    }
                    if model.nextCursor != nil {
                        Button(model.text(.loadMore)) { Task { await model.refresh(userID: userID, more: true) } }.disabled(model.loading)
                    }
                }.padding(.bottom, 104)
            }
            .refreshable { await model.refresh(userID: userID) }
            .onChange(of: model.selectedEventID) { _, id in if let id { proxy.scrollTo(id, anchor: .center) } }
        }.accessibilityIdentifier("matches.inbox")
            .task { await model.refresh(userID: userID) }
    }
}
struct MatchInboxFactory: View {
    let node: MatchInboxNode
    let model: MatchInboxModel
    private var style: ScoutComponentStyle { node.presentation.nativeStyle }
    var body: some View {
        if case .portable(let component) = node.content {
            PortableComponentFactory(component: component, style: style) { ForEach(node.children) { MatchInboxFactory(node: $0, model: model) } }
        } else { contextualBody }
    }
    private var contextualBody: some View {
        content
            .foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .multilineTextAlignment(style.textAlignment)
            .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .padding(style.padding ?? defaultPadding)
            .background(style.background ?? .clear, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(style.border ?? .clear))
    }
    private var defaultPadding: EdgeInsets {
        if case .screen = node.content { return EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16) }; return EdgeInsets()
    }
    @ViewBuilder private var content: some View {
        switch node.content {
        case .portable: EmptyView()
        case .screen:
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 16) { children }
        case .stack(let spacing):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? CGFloat(spacing)) { children }
        case .text(let text, let role):
            Text(text).font(ScoutTheme.font(role == "headline" ? .headline : role == "caption" ? .caption : role == "label" ? .label : .body))
                .fixedSize(horizontal: false, vertical: true)
        case .header(let title, let unreadLabel):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                ScoutLogo(size: .match, artwork: .white)
                HStack {
                    Text(title).font(ScoutTheme.swipeFont(size: 30, weight: .black))
                    Spacer(minLength: 8)
                    if model.pages.first?.overview == nil { Text(unreadLabel).font(ScoutTheme.swipeFont(size: 12, weight: .semibold)).foregroundStyle(style.accent ?? ScoutTheme.mint) }
                }
            }
        case .row(let id, let name, let preview, let context, let time, let label):
            if let event = model.event(id) {
                let row = InboxStyle(model.pages.first?.overview, .row)
                let latest = model.latest(event)
                Button { model.enter(event) } label: {
                    HStack(spacing: row.tokens.spacing ?? style.spacing ?? 12) {
                        MatchAvatar(data: model.image(event), name: name).frame(width: 48, height: 48)
                        VStack(alignment: style.alignment ?? .leading, spacing: 4) {
                            Text(name).font(row.title(ScoutTheme.swipeFont(size: 17, weight: .semibold))).foregroundStyle(row.tokens.foreground ?? style.foreground ?? ScoutTheme.primary)
                            Text(verbatim: latest?.text ?? preview).lineLimit(2).font(row.detail(ScoutTheme.swipeFont(size: 13, weight: .medium))).foregroundStyle(row.tokens.secondaryForeground ?? style.secondaryForeground ?? ScoutTheme.secondary)
                            if latest == nil { Text(context).font(ScoutTheme.swipeFont(size: 11, weight: .medium)).foregroundStyle((row.tokens.accent ?? ScoutTheme.mint)) }
                        }.frame(maxWidth: .infinity, alignment: style.frameAlignment)
                        VStack(spacing: 8) {
                            Text(latest.map { $0.sentAt.formatted(date: Calendar.current.isDateInToday($0.sentAt) ? .omitted : .abbreviated, time: Calendar.current.isDateInToday($0.sentAt) ? .shortened : .omitted) } ?? time).font(ScoutTheme.swipeFont(size: 11, weight: .medium)).foregroundStyle(row.tokens.secondaryForeground ?? style.secondaryForeground ?? ScoutTheme.secondary)
                            if model.isUnread(event) { Circle().fill((row.tokens.accent ?? ScoutTheme.mint)).frame(width: 10, height: 10) }
                        }
                    }.padding(row.tokens.padding ?? EdgeInsets(top: 16, leading: 12, bottom: 16, trailing: 12)).contentShape(Rectangle())
                }.buttonStyle(.plain).id(id).accessibilityLabel(latest.map { name + ", " + $0.text } ?? label)
                    .accessibilityIdentifier("matches.row.\(id.uuidString.lowercased())")
                    .background(model.selectedEventID == id ? (row.tokens.accent ?? ScoutTheme.mint).opacity(0.08) : .clear, in: row.shape(16))
                    .background(row.tokens.background ?? .clear, in: row.shape(16))
                    .task(id: event.photoID) { await model.photo(event) }
            }
        }
    }
    private var children: some View { ForEach(node.children) { AnyView(MatchInboxFactory(node: $0, model: model)) } }
}
struct MatchAvatar: View {
    let data: Data?
    let name: String
    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() }
            else { Circle().fill(ScoutTheme.panel).overlay(Text(String(name.prefix(1))).font(ScoutTheme.swipeFont(size: 17, weight: .semibold)).foregroundStyle(ScoutTheme.cyan)) }
        }.clipShape(Circle()).accessibilityHidden(true)
    }
}
struct NewMatchBanner: View {
    let event: MatchEvent
    let open: () -> Void
    let dismiss: () -> Void
    var body: some View {
        if let copy = event.banner {
            ScoutMatchBanner(category: copy.category, title: copy.title, detail: copy.detail,
                             openLabel: copy.openLabel, dismissLabel: copy.dismissLabel,
                             open: open, dismiss: dismiss)
                .padding(.horizontal, 16).accessibilityIdentifier("matches.banner")
        }
    }
}
