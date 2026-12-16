import UIKit

/// One wheel-only recognizer per window covers the catalog, sheets and unlocked web pages.
@MainActor
final class SmoothWheelScroller: NSObject, UIGestureRecognizerDelegate {
    private let wheel = UIPanGestureRecognizer()
    private weak var target: UIScrollView?
    private var horizontal = WheelMomentum()
    private var vertical = WheelMomentum()
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var position = CGPoint.zero
    private var lastOffset = CGPoint.zero

    init(window: UIWindow) {
        super.init()
        wheel.allowedTouchTypes = []
        wheel.allowedScrollTypesMask = .discrete
        wheel.delegate = self
        wheel.addTarget(self, action: #selector(scroll))
        window.addGestureRecognizer(wheel)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive event: UIEvent) -> Bool {
        event.type == .scroll && !UIAccessibility.isReduceMotionEnabled
    }

    // Only one recognizer should move the content for a given wheel tick.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard let scroll = other.view as? UIScrollView else { return false }
        return other === scroll.panGestureRecognizer
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let window = wheel.view as? UIWindow,
              wheel.modifierFlags.intersection([.command, .control]).isEmpty else { return false }

        let delta = wheel.translation(in: window)
        let direction = delta == .zero ? wheel.velocity(in: window) : delta
        let sideways = abs(direction.x) > abs(direction.y)
        var hit = window.hitTest(wheel.location(in: window), with: nil)
        while let view = hit {
            defer { hit = view.superview }
            guard let scroll = view as? UIScrollView, scroll.isScrollEnabled,
                  !scroll.isPagingEnabled, !scroll.isZooming else { continue }
            let bounds = scroll.offsetBounds
            guard (sideways ? bounds.width : bounds.height) > 0 else { continue }
            if target !== scroll { stop() }
            target = scroll
            return true
        }
        return false
    }

    @objc private func scroll() {
        guard wheel.state != .cancelled, let target, target.isScrollEnabled else {
            stop()
            return
        }
        let delta = wheel.translation(in: wheel.view)
        wheel.setTranslation(.zero, in: wheel.view)
        guard delta != .zero else { return }
        if link == nil || target.contentOffset != lastOffset {
            horizontal = WheelMomentum()
            vertical = WheelMomentum()
            position = target.contentOffset
            lastOffset = position
        }
        horizontal.push(-delta.x)
        vertical.push(-delta.y)
        guard link == nil else { return }

        lastFrame = CACurrentMediaTime()
        let display = CADisplayLink(target: self, selector: #selector(tick))
        display.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        display.add(to: .main, forMode: .common)
        link = display
    }

    @objc private func tick(_ display: CADisplayLink) {
        // Let touch, trackpad, navigation or a page-driven scroll take over immediately.
        guard let target, target.window != nil, target.isScrollEnabled,
              !target.isTracking, !target.isDragging, !target.isZooming,
              target.contentOffset == lastOffset, !UIAccessibility.isReduceMotionEnabled else {
            stop()
            return
        }
        let dt = min(max(display.targetTimestamp - lastFrame, 0), 1.0 / 30)
        lastFrame = display.targetTimestamp
        let limits = target.offsetBounds
        position.x += horizontal.advance(seconds: dt)
        position.y += vertical.advance(seconds: dt)
        if position.x < limits.minX || position.x > limits.maxX {
            position.x = min(max(position.x, limits.minX), limits.maxX)
            horizontal = WheelMomentum()
        }
        if position.y < limits.minY || position.y > limits.maxY {
            position.y = min(max(position.y, limits.minY), limits.maxY)
            vertical = WheelMomentum()
        }
        if #available(iOS 17.4, *) {
            target.withScrollIndicatorsShown {
                target.setContentOffset(position, animated: false)
            }
        } else {
            target.setContentOffset(position, animated: false)
        }
        lastOffset = target.contentOffset
        if horizontal.remaining == 0 && vertical.remaining == 0 {
            // Keep the weak target until the next gesture. A wheel can reverse at an edge.
            link?.invalidate()
            link = nil
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
        target = nil
        horizontal = WheelMomentum()
        vertical = WheelMomentum()
    }
}

private extension UIScrollView {
    var offsetBounds: CGRect {
        let inset = adjustedContentInset
        return CGRect(
            x: -inset.left, y: -inset.top,
            width: max(0, contentSize.width + inset.left + inset.right - bounds.width),
            height: max(0, contentSize.height + inset.top + inset.bottom - bounds.height)
        )
    }
}
