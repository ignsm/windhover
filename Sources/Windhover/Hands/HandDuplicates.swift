import simd

enum HandDuplicates {
    private static let closeShare = 0.2
    private static let closePointsNeeded = 10
    private static let smallestOverlap = 0.2
    private static let palmCorners = [0, 5, 17]

    static func removed(from hands: [Landmarks], pictureSize: SIMD2<Double>) -> [Landmarks] {
        hands.reduce(into: []) { kept, hand in
            if !kept.contains(where: { isSame($0, hand, pictureSize: pictureSize) }) { kept.append(hand) }
        }
    }

    private static func isSame(_ first: Landmarks, _ second: Landmarks, pictureSize: SIMD2<Double>) -> Bool {
        let one = first.points.map { $0 * pictureSize }
        let two = second.points.map { $0 * pictureSize }
        let close = max(palmSpan(one), palmSpan(two)) * closeShare
        let closePoints = zip(one, two).filter { simd_distance($0, $1) < close }.count
        guard closePoints >= closePointsNeeded else { return false }
        let (low, high) = bounds(one)
        let (otherLow, otherHigh) = bounds(two)
        return BoxOverlap.share(low: low, high: high, otherLow: otherLow, otherHigh: otherHigh) > smallestOverlap
    }

    private static func palmSpan(_ points: [SIMD2<Double>]) -> Double {
        let corners = palmCorners.map { points[$0] }
        return max(simd_distance(corners[0], corners[1]), simd_distance(corners[1], corners[2]),
                   simd_distance(corners[2], corners[0]))
    }

    private static func bounds(_ points: [SIMD2<Double>]) -> (low: SIMD2<Double>, high: SIMD2<Double>) {
        (points.dropFirst().reduce(points[0], simd_min), points.dropFirst().reduce(points[0], simd_max))
    }
}
