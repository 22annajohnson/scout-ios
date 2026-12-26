import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Resolve only approved values. Missing overrides retain the original layout.
struct InboxStyle {
    let tokens: ScoutComponentStyle
    private let presentation: InboxPresentation?

    init(_ copy: InboxOverviewCopy?, _ part: InboxPart) {
        presentation = copy?.styles[part]
        tokens = presentation?.tokens.nativeStyle ?? .init()
    }

    func title(_ fallback: Font) -> Font {
        presentation?.fontSize.map { ScoutTheme.swipeFont(size: CGFloat($0), weight: .semibold) } ?? fallback
    }

    func detail(_ fallback: Font) -> Font {
        presentation?.secondarySize.map { ScoutTheme.swipeFont(size: CGFloat($0), weight: .medium) } ?? fallback
    }

    func shape(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: presentation?.cornerRadius.map { CGFloat($0) } ?? radius)
    }
}

struct IncomingMessageBanner: View {
    let inbox: MatchInboxModel
    let notice: MatchInboxModel.Incoming
    let open: () -> Void

    var body: some View {
        let copy = inbox.pages.first?.overview
        let style = InboxStyle(copy, .messageBanner)
        HStack(spacing: style.tokens.spacing ?? 12) {
            Button(action: open) {
                HStack {
                    InboxAvatar(model: inbox, event: notice.event, name: notice.name).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(notice.name).font(style.title(.headline)).foregroundStyle(style.tokens.foreground ?? ScoutTheme.mint)
                        Text(verbatim: notice.message.text).lineLimit(2).font(style.detail(.body))
                            .foregroundStyle(style.tokens.secondaryForeground ?? ScoutTheme.primary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Button { inbox.dismissIncoming() } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
                    .foregroundStyle(style.tokens.accent ?? ScoutTheme.primary)
            }.accessibilityLabel(copy?.dismissLabel ?? "Dismiss")
        }
        .buttonStyle(.plain)
        .padding(style.tokens.padding ?? EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
        .background(style.tokens.background ?? ScoutTheme.panel, in: style.shape(20))
    }
}
