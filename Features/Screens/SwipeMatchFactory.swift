import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Only presented from a validated matched receipt, never from incomingLike or a screen GET.
struct SwipeMatchFactory: View {
    let node: SwipeMatchNode
    let candidateID: UUID
    let model: SwipeModel
    let currentPhoto: Data?
    let dismiss: () -> Void
    var animateEntrance = true
    var directChat = false
    var openMessages: (() -> Void)? = nil
    private var style: ScoutComponentStyle { node.presentation.nativeStyle }
    var body: some View {
        if case .screen = node.content {
            GeometryReader { viewport in
                let compact = viewport.size.height < 740
                let padding = style.padding ?? EdgeInsets()
                let inset: CGFloat = compact ? 10 : 22
                VStack(alignment: style.alignment ?? .leading, spacing: min(style.spacing ?? 24, compact ? 8 : 18)) {
                    ForEach(node.children) { render($0) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(EdgeInsets(top: min(padding.top, inset), leading: padding.leading,
                                    bottom: min(padding.bottom, inset), trailing: padding.trailing))
                .foregroundStyle(style.foreground ?? ScoutTheme.primary)
                .background(style.background ?? ScoutTheme.canvas)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        } else if case .portable(let component) = node.content {
            PortableComponentFactory(component: component, style: style) { ForEach(node.children) { render($0) } }
        } else { contextualBody }
    }
    private var contextualBody: some View {
        content
            .foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .multilineTextAlignment(style.textAlignment)
            .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .padding(style.padding ?? EdgeInsets())
            .background(style.background ?? defaultBackground, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(style.border ?? .clear, lineWidth: 1))
    }
    private var defaultBackground: Color {
        if case .stack(_, let play) = node.content, play { return ScoutTheme.panel }
        return .clear
    }
    @ViewBuilder private var content: some View {
        switch node.content {
        case .portable: EmptyView()
        case .screen: EmptyView()
        case .stack(let spacing, let play):
            HStack(spacing: 12) {
                if play { ScoutMatchPlayIcon() }
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? CGFloat(spacing)) {
                ForEach(node.children) { render($0) }
            }
            }
        case .text(let text, let role):
            Text(text).font(role == "display" ? ScoutTheme.swipeFont(size: 44, weight: .black) : ScoutTheme.font(role == "headline" ? .headline : role == "label" ? .label : role == "caption" ? .caption : .body))
                .fixedSize(horizontal: false, vertical: true)
        case .header(let label):
            HStack(spacing: style.spacing ?? 12) {
                ScoutLogo(size: .match, artwork: .white)
                Spacer()
                Button(action: dismiss) { ScoutSwipeIcon(.menuClose).frame(width: 44, height: 44).background(ScoutTheme.panel, in: Circle()) }
                    .buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier("swipe.match.close")
            }.frame(minHeight: 44)
        case .portraits(let portraits):
            ScoutMatchPortraits(you: portraits.currentPlayerLabel, status: portraits.currentPlayerStatus, name: portraits.candidateName,
                                sport: portraits.candidateSportLabel, currentPhoto: currentPhoto,
                                candidatePhoto: model.imageData(photoID: portraits.candidatePhotoID, candidateID: candidateID), style: style, animateEntrance: animateEntrance)
                .task(id: portraits.candidatePhotoID) { await model.photo(.init(id: portraits.candidatePhotoID, accessibilityLabel: portraits.candidateName), candidateID: candidateID) }
        case .actions(let label, let buttonStyle):
            // Native tab shortcut, available only for a confirmed match with an inbox provider.
            VStack(spacing: 8) {
                if let openMessages, model.canOpenMatchInbox {
                    Button(directChat ? "Send message" : "View in Messages", action: openMessages)
                        .buttonStyle(ScoutPrimaryButtonStyle(style: .init()))
                        .accessibilityIdentifier("swipe.match.messages")
                }
                Button(label, action: dismiss).buttonStyle(ScoutMatchButtonStyle(style: buttonStyle.nativeStyle))
                    .accessibilityIdentifier("swipe.match.continue")
            }
        }
    }
    private func render(_ child: SwipeMatchNode) -> AnyView {
        let childView = SwipeMatchFactory(node: child, candidateID: candidateID, model: model, currentPhoto: currentPhoto, dismiss: dismiss, animateEntrance: animateEntrance, directChat: directChat, openMessages: openMessages)
        switch child.content {
        case .text(_, "display"), .portable(.text(_, "display")):
            return AnyView(childView.lineLimit(1).minimumScaleFactor(0.5))
        case .text(_, "body"), .portable(.text(_, "body")):
            return AnyView(childView.lineLimit(2).minimumScaleFactor(0.65))
        default: return AnyView(childView)
        }
    }
}
