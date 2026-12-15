import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Shared native rendering. Contextual hosts supply only their validated children.
struct PortableComponentFactory<Children: View>: View {
    let component: PortableComponent
    let style: ScoutComponentStyle
    @ViewBuilder let children: () -> Children
    var body: some View {
        switch component {
        case .stack(let spacing, let play):
            HStack(spacing: 12) {
                if play { ScoutMatchPlayIcon() }
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? CGFloat(spacing)) { children() }
                    .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            }.foregroundStyle(style.foreground ?? ScoutTheme.primary)
                .padding(style.padding ?? EdgeInsets())
                .background(style.background ?? (play ? ScoutTheme.panel : .clear), in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(style.border ?? .clear))
        case .text(let text, let role):
            Text(text).font(role == "display" ? ScoutTheme.swipeFont(size: 44, weight: .black) : ScoutTheme.font(role == "headline" ? .headline : role == "label" ? .label : role == "caption" ? .caption : .body))
                .foregroundStyle(style.foreground ?? (role == "body" || role == "caption" ? ScoutTheme.secondary : ScoutTheme.primary)).fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(style.textAlignment).frame(maxWidth: .infinity, alignment: style.frameAlignment)
                .padding(style.padding ?? EdgeInsets()).background(style.background ?? .clear)
        case .introduction(let eyebrow, let title, let detail):
            ScoutIntroduction(eyebrow: eyebrow, title: title, detail: detail, style: style)
        case .notice(let title, let detail, let tone):
            ScoutPanel(style: style) {
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                    Label { Text(title).foregroundStyle(style.foreground ?? ScoutTheme.primary) } icon: {
                        Image(systemName: tone == .info ? "info.circle" : "checkmark.circle").foregroundStyle(style.accent ?? ScoutTheme.cyan)
                    }.font(ScoutTheme.font(.headline))
                    Text(detail).font(ScoutTheme.font(.body)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                }.multilineTextAlignment(style.textAlignment).accessibilityElement(children: .combine)
            }
        case .progress(let label, let accessibility, let current, let total):
            ScoutStepProgress(label: label, accessibilityText: accessibility, current: current, total: total, style: style)
        case .identity(let identity):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                // Keep the age attached to the last word, including when the name wraps.
                let age = Text(identity.age.formatted())
                    .font(ScoutTheme.swipeFont(size: 24, weight: .black))
                    .foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                Text("\(identity.name)\u{00A0}\(age)")
                    .font(ScoutTheme.swipeFont(size: 40, weight: .black))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("\(identity.name), \(identity.age.formatted())")
                if let introduction = identity.introduction { Text(introduction).font(ScoutTheme.font(.body)) }
                Text(identity.sportLabel).font(ScoutTheme.font(.label)).foregroundStyle(style.accent ?? ScoutTheme.cyan)
                if let level = identity.levelLabel { Text(level).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary) }
            }.foregroundStyle(style.foreground ?? ScoutTheme.primary).multilineTextAlignment(style.textAlignment)
                .frame(maxWidth: .infinity, alignment: style.frameAlignment).padding(style.padding ?? EdgeInsets()).background(style.background ?? .clear)
        case .vibe(let vibe):
            ScoutMatchVibe(eyebrow: vibe.eyebrow, title: vibe.title, detail: vibe.detail, traitsHeading: vibe.traitsHeading, basis: vibe.basis,
                traits: vibe.traits.map { .init(label: $0.label, descriptor: $0.descriptor, value: $0.value, color: $0.accent == "mint" ? ScoutTheme.mint : $0.accent == "blue" ? ScoutTheme.blue : ScoutTheme.violet) }, style: style)
        case .stats(let items): ScoutStatGrid(items: items.map { .init(id: $0.id, label: $0.label, value: $0.value) }, style: style)
        case .iconRows(let rows): ScoutIconRows(rows: rows.map { .init(id: $0.id, title: $0.title, detail: $0.detail) }, style: style)
        }
    }
}
