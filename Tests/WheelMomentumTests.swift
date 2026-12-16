// swiftc MouseLockGaming/Browser/WheelMomentum.swift Tests/WheelMomentumTests.swift -o /tmp/wheel-tests && /tmp/wheel-tests
import Foundation

@main
struct WheelMomentumTests {
    static func main() {
        for fps in [60, 90, 120] {
            var axis = WheelMomentum()
            axis.push(54)
            var distance: CGFloat = 0
            for frame in 1...fps {
                let step = axis.advance(seconds: 1 / CGFloat(fps))
                precondition(step >= 0 && step < 15)
                distance += step
                if frame == fps / 10 {
                    precondition(abs(distance - 54 * (1 - 3.2 * exp(-3.2))) < 0.001)
                }
            }
            precondition(axis.remaining == 0 && abs(distance - 54) < 0.001)
        }

        var axis = WheelMomentum()
        var distance: CGFloat = 0
        for _ in 0..<8 {
            axis.push(-24)
            distance += axis.advance(seconds: 0.016)
        }
        precondition(abs(distance + axis.remaining + 192) < 0.001)
        axis.push(6)
        precondition(axis.remaining == 6 && axis.advance(seconds: 0.008) > 0)
        precondition(axis.advance(seconds: 1) > 0 && axis.remaining == 0)
        print("Wheel travel, timing, accumulation and reversal passed")
    }
}
