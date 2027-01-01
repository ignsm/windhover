import simd

struct Landmarks: Equatable {
    static let count = 21

    var points: [SIMD2<Double>]
    var depths: [Double] = []
    var score: Double
    var rightHandScore: Double
}
