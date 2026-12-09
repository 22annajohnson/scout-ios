import ScoutDomain
import SwiftUI
import UIKit

/// The recognizer is attached only to profile-body content, never the photo gallery.
/// Vertical pans fail before recognition, leaving the surrounding UIScrollView in control.
struct SwipePanSurface<Content: View>: UIViewRepresentable {
    var enabled: Bool
    var changed: (CGSize) -> Void
    var ended: (CGSize, CGFloat, Bool) -> Void
    @ViewBuilder var content: () -> Content

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UIView {
        let host = UIHostingController(rootView: content())
        host.view.backgroundColor = .clear
        host.sizingOptions = .intrinsicContentSize
        context.coordinator.host = host
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        pan.cancelsTouchesInView = false
        host.view.addGestureRecognizer(pan)
        context.coordinator.recognizer = pan
        return host.view
    }
    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.host?.rootView = content()
        context.coordinator.recognizer?.isEnabled = enabled
        view.invalidateIntrinsicContentSize()
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        return context.coordinator.host?.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: SwipePanSurface
        var host: UIHostingController<Content>?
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
