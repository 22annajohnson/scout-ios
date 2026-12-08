import SwiftUI

/// Shared fixed screen shell; system keyboard avoidance adjusts the available space.
public struct ScoutScreenLayout<Content: View, Actions: View>: View {
    let content: Content
    let actions: Actions
    public init(@ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.content = content(); self.actions = actions()
    }
    public var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: ScoutTheme.stackGap) {
                content
                Spacer(minLength: 24)
                actions
            }
            .padding(ScoutTheme.pageInset)
            .frame(maxWidth: 560)
            .frame(height: geometry.size.height, alignment: .top)
            .frame(maxWidth: .infinity)
        }
        .background(ScoutAtmosphere())
        .foregroundStyle(ScoutTheme.primary).tint(ScoutTheme.cyan)
        .preferredColorScheme(.dark)
    }
}
