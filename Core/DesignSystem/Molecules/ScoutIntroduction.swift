import SwiftUI

public struct ScoutIntroduction: View {
    let eyebrow: String
    let title: String
    let detail: String
    public init(eyebrow: String, title: String, detail: String) {
        self.eyebrow = eyebrow; self.title = title; self.detail = detail
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !eyebrow.isEmpty {
                Text(eyebrow).font(ScoutTheme.font(.label)).foregroundStyle(ScoutTheme.mint)
            }
            Text(title).font(ScoutTheme.font(.display)).foregroundStyle(ScoutTheme.primary)
                .accessibilityAddTraits(.isHeader)
            Text(detail).font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}
