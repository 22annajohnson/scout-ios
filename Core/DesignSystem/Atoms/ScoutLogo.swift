import SwiftUI

/// Approved outlined artwork, never recreated as type or recolored by UI tokens.
/// The surrounding header must leave at least one quarter of the visible height clear.
public struct ScoutLogo: View {
    public enum Size: CGFloat, CaseIterable {
        case minimum = 80
        case onboarding = 96
        case authentication = 112
    }

    private let size: Size
    public init(size: Size = .authentication) { self.size = size }

    public var body: some View {
        Image("ScoutWordmarkMint", bundle: .module)
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size.rawValue, height: size.rawValue * 269 / 1088)
            .fixedSize()
            .accessibilityLabel("Scout")
            .accessibilityIdentifier("brand.scout")
    }
}

#Preview("Approved header sizes and minimum") {
    VStack(alignment: .leading, spacing: 24) {
        ForEach(ScoutLogo.Size.allCases, id: \.self) { size in
            ScoutLogo(size: size).frame(height: 44)
        }
    }
    .padding(24)
    .background(ScoutTheme.canvas)
}
