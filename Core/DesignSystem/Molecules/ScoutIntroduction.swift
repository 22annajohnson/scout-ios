import SwiftUI

public struct ScoutIntroduction: View {
    let style: ScoutComponentStyle
    let eyebrow: String
    let title: String
    let detail: String
    public init(eyebrow: String, title: String, detail: String, style: ScoutComponentStyle = .init()) {
        self.style = style; self.eyebrow = eyebrow; self.title = title; self.detail = detail
    }
    public var body: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
            if !eyebrow.isEmpty {
                Text(eyebrow).font(ScoutTheme.font(.label)).foregroundStyle(style.accent ?? ScoutTheme.mint)
            }
            Text(title).font(ScoutTheme.font(.display)).foregroundStyle(style.foreground ?? ScoutTheme.primary)
                .accessibilityAddTraits(.isHeader)
            Text(detail).font(ScoutTheme.font(.body)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
        }
        .multilineTextAlignment(style.textAlignment)
        .padding(style.padding ?? EdgeInsets())
        .background(style.background ?? .clear)
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: style.frameAlignment)
    }
}
