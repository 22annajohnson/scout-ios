import SwiftUI

public struct ScoutStepProgress: View {
    let step: Int
    public init(step: Int) { self.step = min(max(step, 1), 4) }
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("QUICK SETUP  /  \(step) OF 4")
                .font(ScoutTheme.font(.label)).foregroundStyle(ScoutTheme.secondary)
            HStack(spacing: 8) {
                ForEach(1...4, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(index <= step ? ScoutTheme.cyan : ScoutTheme.border).frame(height: 4)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quick setup, step \(step) of 4")
    }
}
