import Foundation
import simd

/// Turns the raw head pose into the pose used for rendering.
/// Stages, each with its own switch in `StabilizationParams`:
/// One Euro low-pass -> adaptive dead zone -> rest lock.
/// Nothing here pulls the image back after the head has moved: corrections are
/// folded in only while the head is moving, in proportion to that movement.
struct Stabilizer {
    struct Output {
        var pose = Pose.identity
        var isResting = false
        var isLocked = false
        var deadZoneRadians = 0.0
        var restNoiseRadians = 0.0
    }

    /// Share of the head's own movement that may be spent on removing the lock offset.
    static let absorbFraction = 0.15
    static let autoDeadZoneRange = radians(0.005)...radians(0.1)

    private var orientationFilter = OneEuroQuaternionFilter()
    private var positionFilter = OneEuroVectorFilter()
    private var detector = RestDetector()
    private var noiseReference: simd_quatd?
    private var noiseVariance: Double?
    private var heldOrientation: simd_quatd?
    private var heldPosition: SIMD3<Double>?
    private var locked: Pose?
    private var offset = simd_quatd.identity
    private var positionOffset = SIMD3<Double>(repeating: 0)

    mutating func reset() { self = Stabilizer() }

    /// 0 at rest, 1 in motion; used to fade the dead zone and the pose prediction.
    static func motionFactor(speed: Double, params: StabilizationParams) -> Double {
        let low = radians(params.restEnterDegPerSec)
        let high = max(radians(params.restExitDegPerSec), low + 1e-6)
        let t = min(max((speed - low) / (high - low), 0), 1)
        return t * t * (3 - 2 * t)
    }

    mutating func process(raw: Pose, speed: Double, dt: Double, params: StabilizationParams) -> Output {
        var output = Output()
        var orientation = raw.orientation
        var position = raw.position

        if params.oneEuroEnabled {
            orientation = orientationFilter.filter(orientation, speed: speed, dt: dt,
                                                   minCutoffHz: params.minCutoffHz, beta: params.beta)
            position = positionFilter.filter(position, dt: dt, minCutoffHz: params.positionMinCutoffHz,
                                             beta: params.positionBeta)
        } else {
            orientationFilter.reset()
            positionFilter.reset()
        }

        let resting = params.hysteresisEnabled && detector.update(
            speed: speed, dt: dt, enter: radians(params.restEnterDegPerSec),
            exit: radians(params.restExitDegPerSec), dwell: params.restDwellSeconds)
        if !params.hysteresisEnabled { detector.reset() }
        updateNoiseEstimate(raw: raw.orientation, dt: dt, resting: resting)
        output.restNoiseRadians = sqrt(noiseVariance ?? 0)

        if params.deadZoneEnabled {
            let fade = 1 - Self.motionFactor(speed: speed, params: params)
            let radius = deadZoneRadius(params: params) * fade
            output.deadZoneRadians = radius
            orientation = applyDeadZone(orientation, radius: radius)
            position = applyDeadZone(position, radius: params.positionDeadZoneMM / 1000 * fade)
        } else {
            heldOrientation = nil
            heldPosition = nil
        }

        var current = Pose(orientation: offset * orientation, position: position + positionOffset)
        if params.lockEnabled, resting {
            let lockedPose = locked ?? current
            let positionLimit = params.positionDeadZoneMM / 1000 * 4 + 0.002
            if lockedPose.orientation.angle(to: current.orientation) > radians(params.lockBreakDegrees)
                || simd_distance(lockedPose.position, current.position) > positionLimit {
                release(from: lockedPose, orientation: orientation, position: position)
                detector.forceMotion()
                current = lockedPose
            } else {
                locked = lockedPose
                output.pose = lockedPose
                output.isResting = true
                output.isLocked = true
                return output
            }
        } else if let lockedPose = locked {
            release(from: lockedPose, orientation: orientation, position: position)
            current = lockedPose
        } else {
            absorbOffset(speed: speed, dt: dt, resting: resting)
            current = Pose(orientation: offset * orientation, position: position + positionOffset)
        }
        output.pose = current
        output.isResting = detector.isResting
        return output
    }

    /// Leaves the lock without a jump: the gap between the locked and the live
    /// pose becomes an offset that later melts away during real head movement.
    private mutating func release(from lockedPose: Pose, orientation: simd_quatd, position: SIMD3<Double>) {
        offset = simd_normalize(lockedPose.orientation * orientation.inverse)
        positionOffset = lockedPose.position - position
        locked = nil
    }

    private mutating func absorbOffset(speed: Double, dt: Double, resting: Bool) {
        let angle = offset.angle(to: .identity)
        if angle > 1e-9 {
            let step = min(angle, Self.absorbFraction * speed * dt)
            offset = simd_slerp(offset.aligned(with: .identity), .identity, step / angle)
        }
        if !resting { positionOffset *= exp(-dt / 0.7) }
    }

    private mutating func updateNoiseEstimate(raw: simd_quatd, dt: Double, resting: Bool) {
        guard let reference = noiseReference else {
            noiseReference = raw
            return
        }
        let smoothed = simd_slerp(reference, raw.aligned(with: reference), lowPassAlpha(cutoffHz: 1, dt: dt))
        noiseReference = smoothed
        guard resting else { return }
        let residual = raw.angle(to: smoothed)
        let previous = noiseVariance ?? residual * residual
        noiseVariance = previous + lowPassAlpha(cutoffHz: 0.3, dt: dt) * (residual * residual - previous)
    }

    private func deadZoneRadius(params: StabilizationParams) -> Double {
        guard params.deadZoneAuto, let variance = noiseVariance else { return radians(params.deadZoneDegrees) }
        return min(max(3 * sqrt(variance), Self.autoDeadZoneRange.lowerBound), Self.autoDeadZoneRange.upperBound)
    }

    private mutating func applyDeadZone(_ sample: simd_quatd, radius: Double) -> simd_quatd {
        guard let held = heldOrientation else {
            heldOrientation = sample
            return sample
        }
        let angle = held.angle(to: sample)
        guard angle > radius, angle > 0 else { return held }
        let next = simd_slerp(held, sample.aligned(with: held), (angle - radius) / angle)
        heldOrientation = next
        return next
    }

    private mutating func applyDeadZone(_ sample: SIMD3<Double>, radius: Double) -> SIMD3<Double> {
        guard let held = heldPosition else {
            heldPosition = sample
            return sample
        }
        let distance = simd_distance(held, sample)
        guard distance > radius, distance > 0 else { return held }
        let next = held + (sample - held) * ((distance - radius) / distance)
        heldPosition = next
        return next
    }
}
