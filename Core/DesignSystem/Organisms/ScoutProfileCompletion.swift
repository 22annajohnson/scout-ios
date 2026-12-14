import SwiftUI

/// Scout V2 185:3601. Completion comes from saved server state, never local field guesses.
public struct ScoutProfileCompletion: View {
    let title, summary, detail: String
    let current, total: Int
    let style: ScoutComponentStyle
    public init(title: String, summary: String, detail: String, current: Int, total: Int, style: ScoutComponentStyle = .init()) {
        self.title = title; self.summary = summary; self.detail = detail
        self.current = current; self.total = total; self.style = style
    }
    public var body: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
            Text(title).font(ScoutTheme.font(.headline))
            Text(summary).font(ScoutTheme.font(.label)).foregroundStyle(style.accent ?? ScoutTheme.cyan)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(ScoutTheme.disabled)
                    Capsule().fill(style.accent ?? ScoutTheme.mint)
                        .frame(width: geometry.size.width * CGFloat(min(max(current, 0), max(total, 1))) / CGFloat(max(total, 1)))
                }
            }.frame(height: 8).accessibilityHidden(true)
            Text(detail).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
        }
        .foregroundStyle(style.foreground ?? ScoutTheme.primary)
        .multilineTextAlignment(style.textAlignment)
        .frame(maxWidth: .infinity, alignment: style.frameAlignment)
        .padding(style.padding ?? EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
        .background(style.background ?? ScoutTheme.elevated, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(style.border ?? ScoutTheme.border))
        .accessibilityElement(children: .combine)
    }
}
