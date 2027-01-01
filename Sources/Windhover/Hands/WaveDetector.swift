import Foundation
import simd

struct WaveDetector {
    static let travel = 0.2
    static let seconds = 0.5
    private static let openGap = 0.6
    private static let samples = 4
    private static let wobble = 0.015
    private static let largestJump = 0.4
    private static let closedGap = 0.25
    private static let restSeconds = 0.7

    private var trail: [(time: Double, centre: SIMD2<Double>)] = []
    private var quietUntil = 0.0

    mutating func forget() {
        trail = []
    }

    mutating func rest(until time: Double) {
        quietUntil = max(quietUntil, time)
        trail = []
    }

    mutating func update(near: [Hand], blobs: [SIMD2<Double>]?, time: Double) -> Int? {
        trail.removeAll { time - $0.time > Self.seconds }
        let seen = blobs ?? near.map(\.centre)
        guard time >= quietUntil, seen.count <= 1, near.allSatisfy({ $0.pinchGap > Self.closedGap }) else {
            forget()
            return nil
        }
        guard let centre = seen.first else { return nil }
        if let last = trail.last, simd_distance(last.centre, centre) > Self.largestJump { trail = [] }
        trail.append((time, centre))
        guard trail.count >= Self.samples, near.first.map({ $0.pinchGap > Self.openGap }) ?? false,
              let first = trail.first else { return nil }
        let moved = centre - first.centre
        let way = moved.x < 0 ? -1.0 : 1.0
        let isOneSweep = zip(trail, trail.dropFirst()).allSatisfy { ($1.centre.x - $0.centre.x) * way > -Self.wobble }
        guard isOneSweep else {
            trail.removeFirst()
            return nil
        }
        guard abs(moved.x) >= Self.travel, abs(moved.y) < abs(moved.x) / 2 else { return nil }
        rest(until: time + Self.restSeconds)
        return moved.x < 0 ? -1 : 1
    }
}
