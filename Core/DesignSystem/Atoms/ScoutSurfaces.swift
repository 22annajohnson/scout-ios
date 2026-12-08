import SwiftUI

public struct ScoutAtmosphere: View {
    public init() {}
    public var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                ScoutTheme.canvas
                Image("CourtAtmosphere", bundle: .module)
                    .resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: 520).clipped().opacity(0.18)
                LinearGradient(colors: [ScoutTheme.canvas.opacity(0.25), ScoutTheme.canvas],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 600)
            }
        }
        .ignoresSafeArea().accessibilityHidden(true)
    }
}

public struct ScoutPanel<Content: View>: View {
    private let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View {
        content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(ScoutTheme.elevated, in: RoundedRectangle(cornerRadius: ScoutTheme.panelRadius))
            .overlay(RoundedRectangle(cornerRadius: ScoutTheme.panelRadius).strokeBorder(ScoutTheme.border))
    }
}

public struct ScoutPrimaryButtonStyle: ButtonStyle {
    public init() {}
    @Environment(\.isEnabled) private var isEnabled
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.inverse)
            .padding(16).frame(maxWidth: .infinity, minHeight: 56)
            .background(LinearGradient(colors: [ScoutTheme.mint, ScoutTheme.blue], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 22))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

public struct ScoutTextButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.cyan)
            .padding(12).frame(minHeight: 44).contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
