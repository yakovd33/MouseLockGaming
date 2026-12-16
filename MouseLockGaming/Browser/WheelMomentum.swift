import Foundation

/// One axis of a critically damped scroll. UIKit already supplies accelerated distances in points.
struct WheelMomentum {
    private(set) var remaining: CGFloat = 0
    private var velocity: CGFloat = 0

    mutating func push(_ distance: CGFloat) {
        guard distance != 0 else { return }
        // A reversal brakes the old motion immediately, even during a fast fling.
        if distance.sign != remaining.sign { self = Self() }
        remaining += distance
        velocity += distance * 10
    }

    mutating func advance(seconds: CGFloat) -> CGFloat {
        let rate: CGFloat = 32
        let decay = exp(-rate * seconds)
        let initial = remaining
        let slope = rate * initial - velocity
        remaining = (initial + slope * seconds) * decay
        velocity = (velocity + rate * slope * seconds) * decay
        if abs(remaining) < 0.25 { self = Self() }
        return initial - remaining
    }
}
