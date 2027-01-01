import Foundation
import simd

struct WaveDetector {
    static let travel = 0.12
    static let seconds = 0.4
    private static let openGap = 0.5
    private static let largestJump = 0.4
    private static let closedGap = 0.25
    private static let restSeconds = 1.0

    private var trail: [(time: Double, centre: SIMD2<Double>)] = []
    private var quietUntil = 0.0

    mutating func forget() {
        trail = []
    }

    mutating func rest(until time: Double) {
        quietUntil = max(quietUntil, time)
        trail = []
    }

    mutating func update(near: [Hand], time: Double) -> Int? {
        trail.removeAll { time - $0.time > Self.seconds }
        guard time >= quietUntil, near.count <= 1, near.allSatisfy({ $0.pinchGap > Self.closedGap }) else {
            forget()
            return nil
        }
        guard let hand = near.first else { return nil }
        let centre = hand.centre
        if let last = trail.last, simd_distance(last.centre, centre) > Self.largestJump { trail = [] }
        trail.append((time, centre))
        guard trail.count >= 3, let start = trail.dropLast().max(by: {
            abs(centre.x - $0.centre.x) < abs(centre.x - $1.centre.x)
        }) else { return nil }
        let moved = centre - start.centre
        guard hand.pinchGap > Self.openGap, abs(moved.x) >= Self.travel, abs(moved.y) < abs(moved.x) else { return nil }
        rest(until: time + Self.restSeconds)
        return moved.x < 0 ? -1 : 1
    }
}
