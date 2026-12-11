import ScoutDomain
import SwiftUI
import UIKit

/// Transparent gesture-only overlay. SwiftUI retains ownership of profile layout/rendering.
/// Vertical pans fail before recognition so the ancestor
/// UIScrollView keeps scrolling. No nested hosting controller or independent layout tree.
struct SwipePanSurface: UIViewRepresentable {
    var enabled: Bool
    var tapped: ((Bool) -> Void)? = nil
    var changed: (CGSize) -> Void
    var ended: (CGSize, CGFloat, Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        tap.require(toFail: pan)
        view.addGestureRecognizer(tap)
        context.coordinator.recognizer = pan
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.recognizer?.isEnabled = enabled
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: SwipePanSurface
        weak var recognizer: UIPanGestureRecognizer?
        init(_ parent: SwipePanSurface) { self.parent = parent }
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard parent.enabled, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return SwipeGesturePolicy.isHorizontal(x: velocity.x, y: velocity.y)
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView
        }
        @objc func tap(_ tap: UITapGestureRecognizer) {
            guard parent.enabled, let view = tap.view else { return }
            parent.tapped?(tap.location(in: view).x >= view.bounds.midX)
        }
        @objc func pan(_ pan: UIPanGestureRecognizer) {
            let point = pan.translation(in: pan.view)
            let offset = CGSize(width: point.x, height: point.y)
            switch pan.state {
            case .began, .changed: parent.changed(offset)
            case .ended: parent.ended(offset, pan.velocity(in: pan.view).x, false)
            case .cancelled, .failed: parent.ended(offset, 0, true)
            default: break
            }
        }
    }
}
