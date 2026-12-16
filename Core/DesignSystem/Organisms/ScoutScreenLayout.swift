import SwiftUI

/// Keeps fitting screens fixed; overflowing screens scroll as one uninterrupted composition.
public struct ScoutScreenLayout<Content: View, Actions: View>: View {
    let content: Content
    let actions: Actions
    let style: ScoutComponentStyle
    public init(style: ScoutComponentStyle = .init(), @ViewBuilder content: () -> Content,
                @ViewBuilder actions: () -> Actions) {
        self.style = style; self.content = content(); self.actions = actions()
    }
    private var contentStack: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? ScoutTheme.stackGap) {
            content
        }
        .frame(maxWidth: .infinity, alignment: style.frameAlignment)
    }
    public var body: some View {
        GeometryReader { geometry in
            let padding = style.padding ?? EdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24)
            let availableHeight = max(0, geometry.size.height - padding.top - padding.bottom)
            let gap = style.spacing ?? ScoutTheme.stackGap
            ScrollView {
                VStack(alignment: style.alignment ?? .leading, spacing: 0) {
                    contentStack.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: gap)
                    actions.fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: availableHeight, alignment: .top)
                .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            }
            // Keep a single view hierarchy: keyboard resizing must not replace focused fields.
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("screen.scroll")
            .padding(padding)
            .frame(maxWidth: 560)
            .frame(height: max(0, geometry.size.height), alignment: .top)
            .frame(maxWidth: .infinity)
        }
        .background(ScoutAtmosphere(canvas: style.background ?? ScoutTheme.canvas))
        .foregroundStyle(style.foreground ?? ScoutTheme.primary).tint(style.accent ?? ScoutTheme.cyan)
        .preferredColorScheme(.dark)
    }
}
