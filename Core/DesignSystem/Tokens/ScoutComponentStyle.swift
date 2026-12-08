import SwiftUI

/// Native presentation values resolved from the validated BFF token vocabulary by the factory.
/// Defaults preserve the design system when a supported optional override is omitted.
public struct ScoutComponentStyle {
    public var foreground: Color?
    public var secondaryForeground: Color?
    public var accent: Color?
    public var background: Color?
    public var border: Color?
    public var gradientEnd: Color?
    public var padding: EdgeInsets?
    public var spacing: CGFloat?
    public var alignment: HorizontalAlignment?
    public init(foreground: Color? = nil, secondaryForeground: Color? = nil, accent: Color? = nil,
                background: Color? = nil, border: Color? = nil, gradientEnd: Color? = nil,
                padding: EdgeInsets? = nil, spacing: CGFloat? = nil, alignment: HorizontalAlignment? = nil) {
        self.foreground = foreground; self.secondaryForeground = secondaryForeground
        self.accent = accent; self.background = background; self.border = border
        self.gradientEnd = gradientEnd; self.padding = padding; self.spacing = spacing; self.alignment = alignment
    }
    public var frameAlignment: Alignment {
        if alignment == .center { return .center }
        if alignment == .trailing { return .trailing }
        return .leading
    }
    public var textAlignment: TextAlignment {
        if alignment == .center { return .center }
        if alignment == .trailing { return .trailing }
        return .leading
    }
}
