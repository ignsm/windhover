import simd

struct Palm: Equatable {
    static let keypointCount = 7

    var low: SIMD2<Double>
    var high: SIMD2<Double>
    var keypoints: [SIMD2<Double>]
    var score: Double

    var size: SIMD2<Double> { high - low }
    var wrist: SIMD2<Double> { keypoints[0] }
    var middleKnuckle: SIMD2<Double> { keypoints[2] }

    func mapped(_ place: (SIMD2<Double>) -> SIMD2<Double>) -> Palm {
        Palm(low: place(low), high: place(high), keypoints: keypoints.map(place), score: score)
    }
}
