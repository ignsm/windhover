import simd

struct AimTrail {
    private static let calmSeconds = 0.12
    private static let calmSpeed = 0.5
    private static let seconds = 0.5
    private static let closingSeconds = 0.3
    private static let largestOffset = 0.06

    private var samples: [(time: Double, reach: SIMD2<Double>, gap: Double, centre: SIMD2<Double>)] = []

    mutating func note(_ near: [Hand], time: Double) {
        samples.removeAll { time - $0.time > Self.seconds || near.count != 1 }
        guard near.count == 1 else { return }
        samples.append((time, near[0].pinchPoint - near[0].centre, near[0].pinchGap, near[0].centre))
    }

    func isRushing(at time: Double) -> Bool {
        guard let now = samples.last, let earlier = samples.last(where: { time - $0.time >= Self.calmSeconds }) else {
            return false
        }
        return simd_distance(now.centre, earlier.centre) / (now.time - earlier.time) > Self.calmSpeed
    }

    func offset(toAimOf hand: Hand) -> SIMD2<Double> {
        guard let latest = samples.last?.time,
              let open = samples.filter({ latest - $0.time <= Self.closingSeconds }).max(by: { $0.gap < $1.gap }) else {
            return SIMD2(0, 0)
        }
        let moved = open.reach - (hand.pinchPoint - hand.centre)
        return simd_length(moved) <= Self.largestOffset ? moved : SIMD2(0, 0)
    }
}
