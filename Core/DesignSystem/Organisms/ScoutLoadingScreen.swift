import SwiftUI

/// Native service state, separate from the BFF's screen and authorization state.
public struct ScoutLoadingScreen: View {
    private let title: String
    public init(_ title: String = "Getting Scout ready") { self.title = title }
    public var body: some View {
        VStack(spacing: 24) {
            ScoutLogo()
            ScoutLoadingIndicator(title)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ScoutAtmosphere())
        .accessibilityIdentifier("scout.loading")
    }
}

public struct ScoutLoadingIndicator: View {
    private let title: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false
    public init(_ title: String) { self.title = title }
    public var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(0..<3) { index in
                    Capsule().fill(index == 0 ? ScoutTheme.mint : index == 1 ? ScoutTheme.cyan : ScoutTheme.blue)
                        .frame(width: 5, height: 12)
                        .opacity(reduceMotion ? 1 : (pulsing ? 1 : 0.35))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.65).repeatForever(autoreverses: true).delay(Double(index) * 0.12), value: pulsing)
                }
            }.accessibilityHidden(true)
            Text(title).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
        .onAppear { pulsing = true }
    }
}
