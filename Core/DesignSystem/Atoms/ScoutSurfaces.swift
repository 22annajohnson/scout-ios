import SwiftUI

public struct ScoutAtmosphere: View {
    private let canvas: Color
    public init(canvas: Color = ScoutTheme.canvas) { self.canvas = canvas }
    public var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                canvas
                Image("CourtAtmosphere", bundle: .module)
                    .resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: 520).clipped().opacity(0.18)
                LinearGradient(colors: [canvas.opacity(0.25), canvas],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 600)
            }
        }
        .ignoresSafeArea().accessibilityHidden(true)
    }
}

public struct ScoutPanel<Content: View>: View {
    private let content: Content
    private let style: ScoutComponentStyle
    public init(style: ScoutComponentStyle = .init(), @ViewBuilder content: () -> Content) {
        self.style = style; self.content = content()
    }
    public var body: some View {
        content.padding(style.padding ?? EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20))
            .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .background(style.background ?? ScoutTheme.elevated, in: RoundedRectangle(cornerRadius: ScoutTheme.panelRadius))
            .overlay(RoundedRectangle(cornerRadius: ScoutTheme.panelRadius).strokeBorder(style.border ?? ScoutTheme.border))
    }
}

public struct ScoutPrimaryButtonStyle: ButtonStyle {
    private let style: ScoutComponentStyle
    public init(style: ScoutComponentStyle = .init()) { self.style = style }
    @Environment(\.isEnabled) private var isEnabled
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ScoutTheme.font(.body)).foregroundStyle(style.foreground ?? ScoutTheme.inverse)
            .padding(style.padding ?? EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)).frame(maxWidth: .infinity, minHeight: 56)
            .background(LinearGradient(colors: [style.background ?? ScoutTheme.mint, style.gradientEnd ?? style.background ?? ScoutTheme.blue], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 22))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

public struct ScoutTextButtonStyle: ButtonStyle {
    private let style: ScoutComponentStyle
    public init(style: ScoutComponentStyle = .init()) { self.style = style }
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ScoutTheme.font(.body)).foregroundStyle(style.foreground ?? ScoutTheme.cyan)
            .padding(style.padding ?? EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)).frame(minHeight: 44)
            .background(LinearGradient(colors: [style.background ?? .clear, style.gradientEnd ?? style.background ?? .clear],
                                       startPoint: .leading, endPoint: .trailing))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The match design's secondary continuation action; supplied button colors still override defaults.
public struct ScoutMatchButtonStyle: ButtonStyle {
    private let style: ScoutComponentStyle
    public init(style: ScoutComponentStyle = .init()) { self.style = style }
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ScoutTheme.font(.label)).foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .padding(style.padding ?? EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(LinearGradient(colors: [style.background ?? ScoutTheme.panel, style.gradientEnd ?? style.background ?? ScoutTheme.panel], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(ScoutTheme.border, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
