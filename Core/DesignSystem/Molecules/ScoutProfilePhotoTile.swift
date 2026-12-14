import SwiftUI

/// Scout V2 183:161. The host owns selection/upload; this atom never fetches an image.
public struct ScoutProfilePhotoTile: View {
    public enum State { case empty, uploading, saved, failed }
    let image: Image?
    let state: State
    let label, accessibilityLabel: String
    let action: () -> Void
    public init(image: Image?, state: State, label: String, accessibilityLabel: String, action: @escaping () -> Void) {
        self.image = image; self.state = state; self.label = label
        self.accessibilityLabel = accessibilityLabel; self.action = action
    }
    public var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                if let image {
                    image.resizable().scaledToFill().frame(width: 78, height: 78)
                        .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                        .overlay { if state == .uploading { ProgressView().tint(ScoutTheme.cyan) } }
                } else if state == .uploading || state == .saved {
                    ProgressView().tint(ScoutTheme.cyan).frame(width: 78, height: 78)
                } else {
                    Image(systemName: "plus").font(.title2.bold()).frame(height: 78)
                        .foregroundStyle(ScoutTheme.cyan).accessibilityHidden(true)
                }
                Text(label).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 114).padding(8)
            .background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(ScoutTheme.border))
        }.buttonStyle(.plain).disabled(state == .uploading)
            .accessibilityElement(children: .ignore).accessibilityLabel(accessibilityLabel)
    }
}
