import SwiftUI

/// Reusable photo picker card. A user's image is dynamic content, never the Figma sample person.
public struct ScoutPhotoPickerCard: View {
    let activity: String?
    let image: Image?
    let title: String
    let detail: String
    let accessibilityText: String
    let style: ScoutComponentStyle
    public init(image: Image? = nil, activity: String? = nil, title: String, detail: String, accessibilityText: String, style: ScoutComponentStyle = .init()) {
        self.activity = activity
        self.image = image; self.title = title; self.detail = detail; self.accessibilityText = accessibilityText; self.style = style
    }
    public var body: some View {
        ScoutPanel(style: style) {
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                Group {
                    if activity != nil {
                        ProgressView().tint(ScoutTheme.cyan)
                            .frame(maxWidth: .infinity).frame(height: 156)
                            .accessibilityIdentifier("onboarding.photoActivity")
                    } else if let image {
                        image.resizable().scaledToFill().frame(width: 112, height: 156)
                            .clipShape(RoundedRectangle(cornerRadius: ScoutTheme.fieldRadius))
                            .frame(maxWidth: .infinity)
                    } else {
                        Text("+").font(ScoutTheme.font(.display)).foregroundStyle(style.accent ?? ScoutTheme.cyan)
                            .frame(maxWidth: .infinity).frame(height: 156)
                            .background(ScoutTheme.subtle, in: RoundedRectangle(cornerRadius: ScoutTheme.fieldRadius))
                    }
                }.accessibilityLabel(activity ?? accessibilityText)
                Text(title).font(ScoutTheme.font(.headline)).foregroundStyle(style.foreground ?? ScoutTheme.primary)
                Text(detail).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
            }.multilineTextAlignment(style.textAlignment)
        }
    }
}
