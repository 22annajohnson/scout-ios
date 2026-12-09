import CoreText
import SwiftUI

/// Semantic tokens from Scout V2, auth 262:3970 and onboarding 145:27.
public enum ScoutTheme {
    public static let canvas = Color("scout-surface-canvas", bundle: .module)
    public static let primary = Color("scout-text-primary", bundle: .module)
    public static let secondary = Color("scout-text-secondary", bundle: .module)
    public static let inverse = Color("scout-text-inverse", bundle: .module)
    public static let mint = Color("scout-accent-mint", bundle: .module)
    public static let cyan = Color("scout-accent-cyan", bundle: .module)
    public static let blue = Color("scout-accent-blue", bundle: .module)
    public static let violet = Color("scout-accent-violet", bundle: .module)
    public static let panel = Color("scout-surface-panel", bundle: .module)
    public static let disabled = Color("scout-surface-disabled", bundle: .module)
    public static let glass = Color("scout-surface-glass", bundle: .module)
    public static let elevated = Color("scout-surface-glass-elevated", bundle: .module)
    public static let subtle = Color("scout-surface-glass-subtle", bundle: .module)
    public static let border = Color("scout-border-glass", bundle: .module)
    public static let selected = Color("scout-surface-selected", bundle: .module)
    public static let accentBorder = Color("scout-border-accent", bundle: .module)
    public static let pageInset: CGFloat = 24
    public static let stackGap: CGFloat = 16
    public static let fieldRadius: CGFloat = 16
    public static let panelRadius: CGFloat = 24

    private static let registerFont: Void = {
        if let url = Bundle.module.url(forResource: "Inter", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    public static func font(_ role: TextRole) -> Font {
        _ = registerFont
        switch role {
        case .display: return .custom("Inter", size: 30, relativeTo: .largeTitle).weight(.black)
        case .headline: return .custom("Inter", size: 17, relativeTo: .headline).weight(.bold)
        case .body: return .custom("Inter", size: 15, relativeTo: .body).weight(.medium)
        case .label: return .custom("Inter", size: 12, relativeTo: .caption).weight(.semibold)
        case .caption: return .custom("Inter", size: 12, relativeTo: .caption).weight(.medium)
        }
    }
    public enum TextRole { case display, headline, body, label, caption }

    public static func swipeFont(size: CGFloat, weight: Font.Weight) -> Font {
        _ = registerFont
        return .custom("Inter", size: size, relativeTo: size >= 23 ? .title : .body).weight(weight)
    }
}
