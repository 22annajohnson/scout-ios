import SwiftUI

/// Scout V2 35:240. Values are supplied copy, never inferred statistics.
public struct ScoutStatGrid: View {
    public struct Item: Identifiable {
        public let id, label, value: String
        public init(id: String, label: String, value: String) {
            self.id = id; self.label = label; self.value = value
        }
    }
    let items: [Item]
    let style: ScoutComponentStyle
    @Environment(\.dynamicTypeSize) private var dynamicType
    public init(items: [Item], style: ScoutComponentStyle = .init()) { self.items = items; self.style = style }
    public var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: style.spacing ?? 16, alignment: style.frameAlignment), count: dynamicType.isAccessibilitySize ? 1 : 3), alignment: style.alignment ?? .leading, spacing: style.spacing ?? 16) {
            ForEach(items) { item in
                VStack(alignment: style.alignment ?? .leading, spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        Text(item.value).font(ScoutTheme.swipeFont(size: 16, weight: .black)).fixedSize()
                        Text(item.value).font(ScoutTheme.swipeFont(size: 12, weight: .black)).fixedSize()
                        Text(item.value).font(ScoutTheme.swipeFont(size: 12, weight: .black)).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(item.label).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 70, alignment: style.frameAlignment)
                .padding(12)
                .background(style.background ?? ScoutTheme.glass, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(style.border ?? ScoutTheme.border, lineWidth: 1))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([item.label, item.value].joined(separator: ", "))
            }
        }.foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .multilineTextAlignment(style.textAlignment).padding(style.padding ?? EdgeInsets())
    }
}

/// Scout V2 35:152/161/170. Supplied shield artwork stays in its 24pt slot.
public struct ScoutIconRows: View {
    public struct Row: Identifiable {
        public let id, title, detail: String
        public init(id: String, title: String, detail: String) { self.id = id; self.title = title; self.detail = detail }
    }
    let rows: [Row]
    let style: ScoutComponentStyle
    public init(rows: [Row], style: ScoutComponentStyle = .init()) { self.rows = rows; self.style = style }
    public var body: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 4) {
            ForEach(rows) { row in
                HStack(spacing: 12) {
                    Image("SwipeShield", bundle: .module).renderingMode(.template).resizable().scaledToFit()
                        .frame(width: 17.7, height: 21.7).frame(width: 24, height: 24).accessibilityHidden(true)
                    VStack(alignment: style.alignment ?? .leading, spacing: 4) {
                        Text(row.title).font(ScoutTheme.font(.body))
                        Text(row.detail).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                    }.frame(maxWidth: .infinity, alignment: style.frameAlignment).fixedSize(horizontal: false, vertical: true)
                }.padding(12).frame(minHeight: 72).accessibilityElement(children: .combine)
            }
        }.foregroundStyle(style.foreground ?? ScoutTheme.primary).multilineTextAlignment(style.textAlignment)
            .padding(style.padding ?? EdgeInsets())
            .background(style.background ?? .clear, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(style.border ?? .clear, lineWidth: 1))
    }
}
