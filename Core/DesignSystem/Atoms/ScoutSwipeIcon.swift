import SwiftUI

/// Original Scout V2 vectors. Their export dimensions are preserved inside a 24pt slot.
public struct ScoutSwipeIcon: View {
    public enum Kind: String, CaseIterable {
        case feed = "SwipeNavFeed", messages = "SwipeNavMessages", swipe = "SwipeNavSwipe"
        case discover = "SwipeNavDiscover", profile = "SwipeNavProfile"
        case menu = "SwipeMenu", menuClose = "SwipeMenuClose"
        case pass = "SwipePass", like = "SwipeHeart", bolt = "SwipeBolt"
        var size: CGSize {
            switch self {
            case .pass: CGSize(width: 13.7, height: 13.7)
            case .like: CGSize(width: 22.7373, height: 19.8219)
            case .bolt: CGSize(width: 17.8, height: 21.8001)
            default: CGSize(width: 20, height: 20)
            }
        }
    }
    let kind: Kind
    public init(_ kind: Kind) { self.kind = kind }
    public var body: some View {
        Image(kind.rawValue, bundle: .module).renderingMode(.template).resizable()
            .frame(width: kind.size.width, height: kind.size.height)
            .frame(width: 24, height: 24).accessibilityHidden(true)
    }
}
