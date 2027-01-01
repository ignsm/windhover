import simd

extension Hand {
    init(_ landmarks: Landmarks, heightShare: Double) {
        let points = landmarks.points.map { SIMD2($0.x, $0.y * heightShare) }
        self.init(wrist: points[0], fingers: stride(from: 1, to: Landmarks.count, by: 4).map { Array(points[$0..<$0 + 4]) })
        if landmarks.depths.count == Landmarks.count { pinchDepth = landmarks.depths[4] - landmarks.depths[8] }
    }

    var middle: SIMD2<Double> {
        let points = [wrist] + fingers.flatMap { $0 }
        return points.reduce(SIMD2<Double>(0, 0), +) / Double(points.count)
    }
}
