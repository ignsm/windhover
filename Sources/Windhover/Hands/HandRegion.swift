import Foundation
import simd

struct HandRegion: Equatable {
    var centre: SIMD2<Double>
    var side: Double
    var rotation: Double

    static func whole(pictureSize: SIMD2<Double>) -> HandRegion {
        HandRegion(centre: pictureSize / 2, side: pictureSize.max(), rotation: 0)
    }

    func picturePoint(_ unit: SIMD2<Double>) -> SIMD2<Double> {
        centre + Self.turned((unit - 0.5) * side, by: rotation)
    }

    func overlap(with other: HandRegion) -> Double {
        BoxOverlap.share(low: centre - side / 2, high: centre + side / 2,
                         otherLow: other.centre - other.side / 2, otherHigh: other.centre + other.side / 2)
    }

    static func turned(_ vector: SIMD2<Double>, by angle: Double) -> SIMD2<Double> {
        SIMD2(vector.x * cos(angle) - vector.y * sin(angle), vector.x * sin(angle) + vector.y * cos(angle))
    }

    static func rotation(from base: SIMD2<Double>, to tip: SIMD2<Double>, target: Double) -> Double {
        let angle = target - atan2(base.y - tip.y, tip.x - base.x)
        return angle - 2 * .pi * floor((angle + .pi) / (2 * .pi))
    }
}
