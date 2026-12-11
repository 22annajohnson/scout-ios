import SwiftUI

/// Scout artwork plus standard system controls, each inside a consistent 24pt slot.
public struct ScoutSwipeIcon: View {
    public enum Kind: String, CaseIterable {
        case feed = "SwipeNavFeed", messages = "SwipeNavMessages", swipe = "SwipeNavSwipe"
        case discover = "SwipeNavDiscover", profile = "SwipeNavProfile"
        case menu = "SwipeMenu", menuClose = "xmark"
        case pass = "hand.thumbsdown", like = "SwipeHeart", bolt = "SwipeBolt"
        var size: CGSize {
            switch self {
            case .like: CGSize(width: 22.7373, height: 19.8219)
            case .bolt: CGSize(width: 17.8, height: 21.8001)
            default: CGSize(width: 20, height: 20)
            }
        }
    }
    let kind: Kind
    public init(_ kind: Kind) { self.kind = kind }
    public var body: some View {
        Group {
            switch kind {
            case .pass, .menuClose:
                Image(systemName: kind.rawValue)
                    .font(.system(size: kind == .pass ? 20 : 16, weight: .medium))
            default:
                Image(kind.rawValue, bundle: .module).renderingMode(.template).resizable()
                    .frame(width: kind.size.width, height: kind.size.height)
            }
        }.frame(width: 24, height: 24).accessibilityHidden(true)
    }
}
