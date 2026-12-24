import SwiftUI

/// Reusable brand header organism. The factory supplies content, styling and the typed action.
public struct ScoutNavigationHeader: View {
    let logoSize: ScoutLogo.Size
    let caption: String
    let backLabel: String?
    let enabled: Bool
    let style: ScoutComponentStyle
    let action: () -> Void

    public init(logoSize: ScoutLogo.Size, caption: String, backLabel: String? = nil,
                enabled: Bool = true, style: ScoutComponentStyle = .init(), action: @escaping () -> Void) {
        self.logoSize = logoSize; self.caption = caption; self.backLabel = backLabel
        self.enabled = enabled; self.style = style; self.action = action
    }

    public var body: some View {
        HStack(spacing: style.spacing) {
            ScoutLogo(size: logoSize)
            Spacer()
            if let backLabel {
                Button(action: action) {
                    Text("←").font(ScoutTheme.font(.headline))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(backLabel).disabled(!enabled)
            } else {
                Text(caption).font(ScoutTheme.font(.label))
                    .foregroundStyle(style.foreground ?? ScoutTheme.cyan)
                    .multilineTextAlignment(style.textAlignment)
            }
        }
        .frame(minHeight: 44).padding(style.padding ?? EdgeInsets())
        .foregroundStyle(style.foreground ?? ScoutTheme.primary)
        .background(style.background ?? .clear)
    }
}
