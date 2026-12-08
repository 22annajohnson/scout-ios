import SwiftUI

/// Shared keyboard-aware screen shell. Content grows and scrolls at larger text sizes.
public struct ScoutScreenLayout<Content: View, Actions: View>: View {
    let content: Content
    let actions: Actions
    public init(@ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.content = content(); self.actions = actions()
    }
    public var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: ScoutTheme.stackGap) {
                    content
                    Spacer(minLength: 24)
                    actions
                }
                .padding(ScoutTheme.pageInset)
                .frame(maxWidth: 560)
                .frame(minHeight: geometry.size.height, alignment: .top)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(ScoutAtmosphere())
        .foregroundStyle(ScoutTheme.primary).tint(ScoutTheme.cyan)
        .preferredColorScheme(.dark)
    }
}
