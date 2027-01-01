import simd

enum PalmSuppression {
    static let largestOverlap = 0.3

    static func merged(_ palms: [Palm], largestOverlap: Double = largestOverlap) -> [Palm] {
        var waiting = palms.sorted { $0.score > $1.score }
        var kept: [Palm] = []
        while let best = waiting.first {
            let group = waiting.filter { overlap($0, best) > largestOverlap }
            guard !group.isEmpty else {
                kept.append(best)
                waiting.removeFirst()
                continue
            }
            kept.append(average(group, score: best.score))
            waiting.removeAll { overlap($0, best) > largestOverlap }
        }
        return kept
    }

    private static func overlap(_ first: Palm, _ second: Palm) -> Double {
        BoxOverlap.share(low: first.low, high: first.high, otherLow: second.low, otherHigh: second.high)
    }

    private static func average(_ group: [Palm], score: Double) -> Palm {
        let total = group.reduce(0) { $0 + $1.score }
        func mean(_ value: (Palm) -> SIMD2<Double>) -> SIMD2<Double> {
            group.reduce(SIMD2<Double>()) { $0 + value($1) * $1.score } / total
        }
        return Palm(low: mean(\.low), high: mean(\.high),
                    keypoints: (0..<Palm.keypointCount).map { index in mean { $0.keypoints[index] } }, score: score)
    }
}
