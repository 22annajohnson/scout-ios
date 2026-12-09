import SwiftUI

/// Onboarding / Choice Card: content and availability are supplied by the component factory.
public struct ScoutChoiceCard: View {
    let title: String
    let detail: String
    let status: String
    let selected: Bool
    let available: Bool
    let style: ScoutComponentStyle
    let action: () -> Void
    public init(title: String, detail: String, status: String, selected: Bool, available: Bool, style: ScoutComponentStyle = .init(), action: @escaping () -> Void) {
        self.title = title; self.detail = detail; self.status = status
        self.selected = selected; self.available = available; self.style = style; self.action = action
    }
    private var panelStyle: ScoutComponentStyle {
        var resolved = style
        resolved.background = style.background ?? (selected ? ScoutTheme.selected : ScoutTheme.elevated)
        resolved.border = style.border ?? (selected ? ScoutTheme.accentBorder : ScoutTheme.border)
        return resolved
    }
    public var body: some View {
        Button(action: action) {
            ScoutPanel(style: panelStyle) {
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                    Text(title).font(ScoutTheme.font(.headline)).foregroundStyle(style.foreground ?? (available ? ScoutTheme.primary : ScoutTheme.secondary))
                    Text(detail).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                    Text(status).font(ScoutTheme.font(.label)).foregroundStyle(style.accent ?? (available ? ScoutTheme.cyan : ScoutTheme.secondary))
                }.frame(maxWidth: .infinity, alignment: style.frameAlignment).multilineTextAlignment(style.textAlignment)
            }
        }
        .buttonStyle(.plain).disabled(!available)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Onboarding / Photo Starter. A user's image is dynamic content, never the Figma sample person.
public struct ScoutPhotoStarter: View {
    let image: Image?
    let title: String
    let detail: String
    let accessibilityText: String
    let style: ScoutComponentStyle
    public init(image: Image? = nil, title: String, detail: String, accessibilityText: String, style: ScoutComponentStyle = .init()) {
        self.image = image; self.title = title; self.detail = detail; self.accessibilityText = accessibilityText; self.style = style
    }
    public var body: some View {
        ScoutPanel(style: style) {
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                Group {
                    if let image {
                        image.resizable().scaledToFill().frame(width: 112, height: 156)
                            .clipShape(RoundedRectangle(cornerRadius: ScoutTheme.fieldRadius))
                            .frame(maxWidth: .infinity)
                    } else {
                        Text("+").font(ScoutTheme.font(.display)).foregroundStyle(style.accent ?? ScoutTheme.cyan)
                            .frame(maxWidth: .infinity).frame(height: 156)
                            .background(ScoutTheme.subtle, in: RoundedRectangle(cornerRadius: ScoutTheme.fieldRadius))
                    }
                }.accessibilityLabel(accessibilityText)
                Text(title).font(ScoutTheme.font(.headline)).foregroundStyle(style.foreground ?? ScoutTheme.primary)
                Text(detail).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
            }.multilineTextAlignment(style.textAlignment)
        }
    }
}
