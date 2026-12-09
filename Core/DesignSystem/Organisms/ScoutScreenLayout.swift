import SwiftUI

/// Keeps fitting screens fixed; overflowing screens scroll as one uninterrupted composition.
public struct ScoutScreenLayout<Content: View, Actions: View>: View {
    let content: Content
    let actions: Actions
    @State private var naturalHeight: CGFloat = 0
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
            let overflows = naturalHeight + gap > availableHeight
            ScrollView {
                VStack(alignment: style.alignment ?? .leading, spacing: 0) {
                    contentStack.fixedSize(horizontal: false, vertical: true)
                        .background { GeometryReader { proxy in Color.clear.preference(key: ContentHeight.self, value: proxy.size.height) } }
                    Spacer(minLength: gap)
                    actions.fixedSize(horizontal: false, vertical: true)
                        .background { GeometryReader { proxy in Color.clear.preference(key: ContentHeight.self, value: proxy.size.height) } }
                }
                .frame(minHeight: availableHeight, alignment: .top)
                .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            }
            // Keep a single view hierarchy: keyboard resizing must not replace focused fields.
            .onPreferenceChange(ContentHeight.self) { naturalHeight = $0 }
            .scrollDisabled(!overflows)
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier(overflows ? "screen.overflow" : "screen.fixed")
            .padding(padding)
            .frame(maxWidth: 560)
            .frame(height: geometry.size.height, alignment: .top)
            .frame(maxWidth: .infinity)
        }
        .background(ScoutAtmosphere(canvas: style.background ?? ScoutTheme.canvas))
        .foregroundStyle(style.foreground ?? ScoutTheme.primary).tint(style.accent ?? ScoutTheme.cyan)
        .preferredColorScheme(.dark)
    }
}

private struct ContentHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}
