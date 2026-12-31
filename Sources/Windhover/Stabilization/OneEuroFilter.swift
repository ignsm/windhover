import Foundation
import simd

func lowPassAlpha(cutoffHz: Double, dt: Double) -> Double {
    guard cutoffHz > 0, dt > 0 else { return 1 }
    let tau = 1 / (2 * .pi * cutoffHz)
    return dt / (tau + dt)
}

struct OneEuroQuaternionFilter {
    private(set) var value: simd_quatd?

    mutating func reset() { value = nil }

    mutating func filter(_ sample: simd_quatd, speed: Double, dt: Double,
                         minCutoffHz: Double, beta: Double) -> simd_quatd {
        guard let previous = value else {
            value = sample
            return sample
        }
        let cutoff = minCutoffHz + beta * max(speed, 0)
        let alpha = lowPassAlpha(cutoffHz: cutoff, dt: dt)
        let next = simd_slerp(previous, sample.aligned(with: previous), alpha)
        value = next
        return next
    }
}

struct OneEuroVectorFilter {
    private(set) var value: SIMD3<Double>?
    private var speed = 0.0

    mutating func reset() {
        value = nil
        speed = 0
    }

    mutating func filter(_ sample: SIMD3<Double>, dt: Double,
                         minCutoffHz: Double, beta: Double) -> SIMD3<Double> {
        guard let previous = value, dt > 0 else {
            value = sample
            return sample
        }
        let rawSpeed = simd_length(sample - previous) / dt
        speed += lowPassAlpha(cutoffHz: 2, dt: dt) * (rawSpeed - speed)
        let alpha = lowPassAlpha(cutoffHz: minCutoffHz + beta * speed, dt: dt)
        let next = previous + alpha * (sample - previous)
        value = next
        return next
    }
}
