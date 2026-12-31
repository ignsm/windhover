import Foundation

/// Rest / motion state with hysteresis: the head must stay under the enter
/// threshold for a dwell time to count as resting, and leaves rest at once
/// when it crosses the higher exit threshold.
struct RestDetector {
    private(set) var isResting = false
    private var quietTime = 0.0

    mutating func reset() {
        isResting = false
        quietTime = 0
    }

    /// Forces the motion state, for when the pose itself shows movement.
    mutating func forceMotion() {
        isResting = false
        quietTime = 0
    }

    /// `speed` is in rad/s; thresholds are in rad/s.
    mutating func update(speed: Double, dt: Double, enter: Double, exit: Double, dwell: Double) -> Bool {
        if isResting {
            if speed > max(exit, enter) { forceMotion() }
        } else if speed < enter {
            quietTime += dt
            if quietTime >= dwell { isResting = true }
        } else {
            quietTime = 0
        }
        return isResting
    }
}
