import Foundation

struct RestDetector {
    private(set) var isResting = false
    private var quietTime = 0.0

    mutating func reset() {
        isResting = false
        quietTime = 0
    }

    mutating func forceMotion() {
        isResting = false
        quietTime = 0
    }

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
