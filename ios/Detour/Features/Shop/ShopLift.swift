import SwiftUI
import UIKit

/// Press and hold inside a scroll view to lift something. It sits on the scroll view itself: a SwiftUI
/// hold on each tile stops swipes from scrolling. Points are in the window, SwiftUI's global space.
struct ShopLift: UIViewRepresentable {
    var enabled: Bool
    /// Returns false when there is nothing to lift there.
    var began: (CGPoint) -> Bool
    var moved: (CGPoint) -> Void
    var ended: (_ cancelled: Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.coordinator = context.coordinator
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        context.coordinator.parent = self
        context.coordinator.press.isEnabled = enabled
    }

    static func dismantleUIView(_ probe: Probe, coordinator: Coordinator) { coordinator.detach() }

    /// Finds the scroll view it was placed in.
    final class Probe: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            var view = superview
            while let current = view, !(current is UIScrollView) { view = current.superview }
            if let view { coordinator?.attach(to: view) }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: ShopLift
        let press = UILongPressGestureRecognizer()

        init(_ parent: ShopLift) {
            self.parent = parent
            super.init()
            press.minimumPressDuration = 0.25
            press.delegate = self
            press.addTarget(self, action: #selector(changed))
        }

        func attach(to view: UIView) {
            guard press.view !== view else { return }
            detach()
            view.addGestureRecognizer(press)
        }

        func detach() { press.view?.removeGestureRecognizer(press) }

        /// The tile is a button, whose own press would otherwise win. Scrolling stays either-or.
        nonisolated func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            MainActor.assumeIsolated { !(other is UIPanGestureRecognizer) }
        }

        @objc private func changed() {
            let point = press.location(in: nil)
            switch press.state {
            case .began:
                // Turning it off and on drops a hold that missed every tile.
                if !parent.began(point) { press.isEnabled = false; press.isEnabled = true }
            case .changed: parent.moved(point)
            case .ended: parent.ended(false)
            case .cancelled, .failed: parent.ended(true)
            default: break
            }
        }
    }
}
