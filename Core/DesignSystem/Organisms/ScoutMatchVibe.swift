import SwiftUI

/// Scout V2 124:7183. Values and all displayed copy come from the composed card.
public struct ScoutMatchVibe: View {
    public struct Trait: Identifiable {
        public let label: String
        public let descriptor: String
        public let value: Double
        public let color: Color
        public var id: String { label }
        public init(label: String, descriptor: String, value: Double, color: Color) {
            self.label = label; self.descriptor = descriptor; self.value = value; self.color = color
        }
    }
    let eyebrow: String
    let title: String
    let detail: String
    let traitsHeading: String?
    let basis: String?
    let traits: [Trait]
    let style: ScoutComponentStyle
    public init(eyebrow: String, title: String, detail: String, traitsHeading: String?, basis: String?, traits: [Trait], style: ScoutComponentStyle = .init()) {
        self.eyebrow = eyebrow; self.title = title; self.detail = detail
        self.traitsHeading = traitsHeading; self.basis = basis; self.traits = traits; self.style = style
    }
    public var body: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
            VStack(alignment: style.alignment ?? .leading, spacing: 8) {
                Text(eyebrow).font(ScoutTheme.swipeFont(size: 10, weight: .bold)).foregroundStyle(style.accent ?? ScoutTheme.mint)
                Text(title).font(ScoutTheme.swipeFont(size: 23, weight: .bold))
                Text(detail).font(ScoutTheme.swipeFont(size: 14, weight: .regular)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
            }
            if !traits.isEmpty {
                Rectangle().fill(style.border ?? ScoutTheme.border).frame(height: 1).accessibilityHidden(true)
                if let traitsHeading { Text(traitsHeading).font(ScoutTheme.swipeFont(size: 10, weight: .bold)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary) }
                ForEach(traits) { trait in
                    VStack(spacing: 8) {
                        HStack {
                            Text(trait.label).font(ScoutTheme.font(.label))
                            Spacer(minLength: 8)
                            Text(trait.descriptor).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                        }
                        HStack(spacing: 4) {
                            ForEach(0..<5) { index in
                                GeometryReader { geometry in
                                    ZStack(alignment: .leading) {
                                        ScoutTheme.disabled
                                        trait.color.frame(width: geometry.size.width * min(1, max(0, trait.value - Double(index))))
                                    }.clipShape(Capsule())
                                }.frame(height: 5)
                            }
                        }.accessibilityHidden(true)
                    }.accessibilityElement(children: .combine)
                }
            }
            if let basis { Text(basis).font(ScoutTheme.swipeFont(size: 11, weight: .medium)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary) }
        }
        .multilineTextAlignment(style.textAlignment)
        .frame(maxWidth: .infinity, alignment: style.frameAlignment)
        .padding(style.padding ?? EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
        .foregroundStyle(style.foreground ?? ScoutTheme.primary)
        .background(style.background ?? ScoutTheme.subtle, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(style.border ?? ScoutTheme.border, lineWidth: 1))
    }
}
