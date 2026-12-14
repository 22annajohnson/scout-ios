import ScoutDesignSystem
import SwiftUI

struct SwipeRadiusOffer: View {
    let current: Int?
    let maximum: Int
    let accept: (Int) -> Void
    let decline: () -> Void
    @State private var choice: Double

    init(current: Int?, maximum: Int, accept: @escaping (Int) -> Void, decline: @escaping () -> Void) {
        self.current = current
        self.maximum = maximum
        self.accept = accept
        self.decline = decline
        _choice = State(initialValue: Double(maximum))
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.circle").font(.largeTitle).foregroundStyle(ScoutTheme.mint)
            Text("Look a little farther?").font(ScoutTheme.font(.headline))
            Text("You've seen the nearby players. Your saved search radius won’t change.")
                .foregroundStyle(ScoutTheme.secondary)
            if let current {
                Text("Saved radius · \(current) mi").font(ScoutTheme.font(.label))
                if current + 1 < maximum {
                    Slider(value: $choice, in: Double(current + 1)...Double(maximum), step: 1)
                        .tint(ScoutTheme.mint).accessibilityLabel("Temporary search radius")
                        .accessibilityValue("\(Int(choice)) miles")
                }
            }
            Button("Show players within \(Int(choice)) mi") { accept(Int(choice)) }
                .buttonStyle(ScoutPrimaryButtonStyle())
            Button("Keep my radius", action: decline).foregroundStyle(ScoutTheme.cyan).frame(minHeight: 44)
        }.multilineTextAlignment(.center).foregroundStyle(ScoutTheme.primary)
            .padding(20).background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 24))
    }
}

#if DEBUG
#Preview("Temporary search radius") {
    SwipeRadiusOffer(current: 12, maximum: 62, accept: { _ in }, decline: {})
        .padding().background(ScoutTheme.canvas)
}
#endif
