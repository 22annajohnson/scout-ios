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
            Text("This updates your search radius in Profile and shows players within that distance.")
                .foregroundStyle(ScoutTheme.secondary)
            if let current {
                Text("Saved radius · \(current) mi").font(ScoutTheme.font(.label))
                if current + 1 < maximum {
                    HStack(spacing: 8) {
                        Button { choice -= 1 } label: {
                            Image(systemName: "minus.circle").frame(width: 44, height: 44)
                        }.disabled(choice <= Double(current + 1)).accessibilityLabel("Decrease radius")
                        Slider(value: $choice, in: Double(current + 1)...Double(maximum), step: 1)
                            .tint(ScoutTheme.mint).accessibilityLabel("Search radius")
                            .accessibilityValue("\(Int(choice)) miles")
                        Button { choice += 1 } label: {
                            Image(systemName: "plus.circle").frame(width: 44, height: 44)
                        }.disabled(choice >= Double(maximum)).accessibilityLabel("Increase radius")
                    }.font(.title2).foregroundStyle(ScoutTheme.mint)
                }
            }
            Button("Save radius of \(Int(choice)) mi") { accept(Int(choice)) }
                .buttonStyle(ScoutPrimaryButtonStyle())
            Button("Keep my radius", action: decline).foregroundStyle(ScoutTheme.cyan).frame(minHeight: 44)
        }.multilineTextAlignment(.center).foregroundStyle(ScoutTheme.primary)
            .padding(20).background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 24))
    }
}

#if DEBUG
#Preview("Search radius") {
    SwipeRadiusOffer(current: 12, maximum: 62, accept: { _ in }, decline: {})
        .padding().background(ScoutTheme.canvas)
}
#endif
