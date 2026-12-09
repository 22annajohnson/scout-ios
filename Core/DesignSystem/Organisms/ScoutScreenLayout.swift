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
            ViewThatFits(in: .vertical) {
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? ScoutTheme.stackGap) {
                    contentStack.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    actions.fixedSize(horizontal: false, vertical: true)
                }
                ScrollView {
                    VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? ScoutTheme.stackGap) {
                        contentStack
                        actions
                    }
                    .frame(maxWidth: .infinity, alignment: style.frameAlignment)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityIdentifier("screen.overflow")
            }
            .padding(style.padding ?? EdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24))
            .frame(maxWidth: 560)
            .frame(height: geometry.size.height, alignment: .top)
            .frame(maxWidth: .infinity)
        }
        .background(ScoutAtmosphere(canvas: style.background ?? ScoutTheme.canvas))
        .foregroundStyle(style.foreground ?? ScoutTheme.primary).tint(style.accent ?? ScoutTheme.cyan)
        .preferredColorScheme(.dark)
    }
}
