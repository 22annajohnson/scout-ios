import SwiftUI

public struct ScoutStepProgress: View {
    let label: String
    let accessibilityText: String
    let current: Int
    let total: Int
    let style: ScoutComponentStyle
    public init(label: String, accessibilityText: String, current: Int, total: Int,
                style: ScoutComponentStyle = .init()) {
        self.label = label; self.accessibilityText = accessibilityText
        self.total = min(max(total, 1), 12); self.current = min(max(current, 0), self.total)
        self.style = style
    }
    public var body: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
            Text(label).font(ScoutTheme.font(.label)).foregroundStyle(style.foreground ?? ScoutTheme.secondary)
            HStack(spacing: style.spacing ?? 8) {
                ForEach(1...total, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(index <= current ? (style.accent ?? ScoutTheme.cyan) : (style.border ?? ScoutTheme.border))
                        .frame(height: 4)
                }
            }
        }
        .padding(style.padding ?? EdgeInsets())
        .background(style.background ?? .clear)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}
