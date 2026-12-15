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
    var openMessages: (() -> Void)? = nil
    private var style: ScoutComponentStyle { node.presentation.nativeStyle }
    var body: some View {
        if case .portable(let component) = node.content {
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
        case .screen:
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 24) {
                ForEach(node.children) { child in
                    if case .actions = child.content { Spacer(minLength: 24) }
                    render(child)
                }
            }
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
            if let openMessages, model.canOpenMatchInbox {
                Button("View in Messages", action: openMessages)
                    .buttonStyle(ScoutPrimaryButtonStyle(style: .init()))
                    .accessibilityIdentifier("swipe.match.messages")
            }
            Button(label, action: dismiss).buttonStyle(ScoutMatchButtonStyle(style: buttonStyle.nativeStyle))
                .accessibilityIdentifier("swipe.match.continue")
        }
    }
    private func render(_ child: SwipeMatchNode) -> AnyView {
        AnyView(SwipeMatchFactory(node: child, candidateID: candidateID, model: model, currentPhoto: currentPhoto, dismiss: dismiss, animateEntrance: animateEntrance, openMessages: openMessages))
    }
}
