import SwiftUI
import UIKit

/// Configure only this card's enclosing scroll view. Long profiles still scroll,
/// but dragging beyond either content edge does not expose empty overscroll space.
struct SwipeScrollBoundary: UIViewRepresentable {
    func makeUIView(context: Context) -> Marker { Marker() }
    func updateUIView(_ view: Marker, context: Context) { view.configureAncestor() }

    final class Marker: UIView {
        override func didMoveToWindow() { super.didMoveToWindow(); configureAncestor() }
        override func didMoveToSuperview() { super.didMoveToSuperview(); configureAncestor() }
        override func layoutSubviews() { super.layoutSubviews(); configureAncestor() }
        func configureAncestor() {
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView {
                    scroll.bounces = false
                    scroll.alwaysBounceVertical = false
                    return
                }
                ancestor = view.superview
            }
        }
    }
}
