import SwiftUI

/// Scout V2 502:4403. Copy/actions are supplied; the close control never navigates.
public struct ScoutMatchBanner: View {
    let category, title, detail, openLabel, dismissLabel: String
    let open, dismiss: () -> Void
    public init(category: String, title: String, detail: String, openLabel: String, dismissLabel: String,
                open: @escaping () -> Void, dismiss: @escaping () -> Void) {
        self.category = category; self.title = title; self.detail = detail
        self.openLabel = openLabel; self.dismissLabel = dismissLabel; self.open = open; self.dismiss = dismiss
    }
    public var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: open) {
                HStack(alignment: .top, spacing: 10) {
                    Image("MatchUser", bundle: .module).resizable().scaledToFit()
                        .frame(width: 16.225, height: 17.14).frame(width: 22, height: 22)
                        .frame(width: 40, height: 40).background(ScoutTheme.mint, in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(category).font(ScoutTheme.swipeFont(size: 10, weight: .bold)).foregroundStyle(ScoutTheme.mint)
                        Text(title).font(ScoutTheme.swipeFont(size: 15, weight: .bold)).foregroundStyle(ScoutTheme.primary)
                        Text(detail).font(ScoutTheme.swipeFont(size: 13, weight: .medium)).foregroundStyle(ScoutTheme.secondary)
                        Text(openLabel).font(ScoutTheme.swipeFont(size: 12, weight: .bold)).foregroundStyle(ScoutTheme.mint)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("\(category). \(title). \(detail). \(openLabel)")
            Button(action: dismiss) { Image(systemName: "xmark").font(.system(size: 16, weight: .medium)).frame(width: 44, height: 44) }
                .buttonStyle(.plain).foregroundStyle(ScoutTheme.primary).accessibilityLabel(dismissLabel)
        }.padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 14)
            .background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(ScoutTheme.mint, lineWidth: 1))
            .fixedSize(horizontal: false, vertical: true)
    }
}
