import SwiftUI

/// Approved outlined artwork, never recreated as type or recolored by UI tokens.
/// The surrounding header must leave at least one quarter of the visible height clear.
public struct ScoutLogo: View {
    public enum Size: CGFloat, CaseIterable {
        case minimum = 80
        case onboarding = 96
        case match = 100
        case authentication = 112
    }

    public enum Artwork { case mint, white }
    private let size: Size
    private let artwork: Artwork
    public init(size: Size = .authentication, artwork: Artwork = .mint) { self.size = size; self.artwork = artwork }

    public var body: some View {
        Image(artwork == .white ? "ScoutWordmarkWhite" : "ScoutWordmarkMint", bundle: .module)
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
