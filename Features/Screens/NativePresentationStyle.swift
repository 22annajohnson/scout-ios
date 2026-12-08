import ScoutDesignSystem
import ScoutDomain
import SwiftUI

extension ComponentPresentation {
    var nativeStyle: ScoutComponentStyle {
        ScoutComponentStyle(foreground: foreground?.nativeColor, secondaryForeground: secondaryForeground?.nativeColor,
                            accent: accent?.nativeColor, background: background?.nativeColor, border: border?.nativeColor,
                            gradientEnd: backgroundEnd?.nativeColor,
                            padding: padding.map { EdgeInsets(top: CGFloat($0.top), leading: CGFloat($0.leading), bottom: CGFloat($0.bottom), trailing: CGFloat($0.trailing)) },
                            spacing: spacing.map(CGFloat.init), alignment: alignment?.nativeAlignment)
    }
}
private extension PresentationAlignment {
    var nativeAlignment: HorizontalAlignment {
        switch self { case .leading: .leading; case .center: .center; case .trailing: .trailing }
    }
}
private extension PresentationColor {
    var nativeColor: Color {
        switch self {
        case .primary: ScoutTheme.primary
        case .secondary: ScoutTheme.secondary
        case .inverse: ScoutTheme.inverse
        case .mint: ScoutTheme.mint
        case .cyan: ScoutTheme.cyan
        case .blue: ScoutTheme.blue
        case .canvas: ScoutTheme.canvas
        case .glass: ScoutTheme.glass
        case .elevated: ScoutTheme.elevated
        case .subtle: ScoutTheme.subtle
        case .border: ScoutTheme.border
        case .clear: .clear
        }
    }
}
