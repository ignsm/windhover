import Foundation
import simd

/// Smoothing factor of a first-order low-pass for one time step.
func lowPassAlpha(cutoffHz: Double, dt: Double) -> Double {
    guard cutoffHz > 0, dt > 0 else { return 1 }
    let tau = 1 / (2 * .pi * cutoffHz)
    return dt / (tau + dt)
}

/// One Euro filter on a unit quaternion. The cut-off rises with head speed,
/// so the image is steady at rest and follows without lag in motion.
/// Works on the quaternion directly (slerp), so there is no Euler wrap or gimbal lock.
struct OneEuroQuaternionFilter {
    private(set) var value: simd_quatd?

    mutating func reset() { value = nil }

    /// `speed` is the head's angular speed in rad/s, taken from the gyro.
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

/// One Euro filter on a position vector. Speed is estimated from the samples.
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
