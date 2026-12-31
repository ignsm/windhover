import Foundation

/// Every mechanism has its own switch so each can be A/B-tested alone.
struct StabilizationParams: Codable, Equatable {
    /// Adaptive low-pass on the orientation quaternion (One Euro).
    var oneEuroEnabled = true
    /// Cut-off while the head is still, Hz. Lower = steadier, more lag at onset.
    var minCutoffHz = 1.5
    /// Cut-off growth per rad/s of head speed. Higher = less lag in motion.
    var beta = 80.0

    /// Backlash zone that swallows sensor noise while the head is still.
    var deadZoneEnabled = true
    /// Radius follows the measured rest noise (3 sigma) instead of the fixed value.
    var deadZoneAuto = true
    var deadZoneDegrees = 0.03

    /// Rest / motion state machine with separate enter and exit thresholds.
    var hysteresisEnabled = true
    var restEnterDegPerSec = 1.0
    var restExitDegPerSec = 2.5
    var restDwellSeconds = 0.25

    /// Freeze the whole transform while at rest.
    var lockEnabled = true
    /// The lock opens when the head has turned this far from the locked pose.
    var lockBreakDegrees = 0.12

    /// Align the texel grid to display pixels while at rest.
    var pixelSnapEnabled = true

    /// Scale pose prediction down to zero at rest (prediction amplifies gyro noise).
    var adaptivePrediction = true

    /// 6DoF position smoothing.
    var positionMinCutoffHz = 1.0
    var positionBeta = 20.0
    var positionDeadZoneMM = 0.5

    static let off = StabilizationParams(
        oneEuroEnabled: false, deadZoneEnabled: false, hysteresisEnabled: false,
        lockEnabled: false, pixelSnapEnabled: false, adaptivePrediction: false)

    static let low = StabilizationParams(
        minCutoffHz: 4.0, beta: 120.0, deadZoneAuto: false, deadZoneDegrees: 0.012,
        restEnterDegPerSec: 0.6, restExitDegPerSec: 1.5, restDwellSeconds: 0.4,
        lockEnabled: false, positionMinCutoffHz: 2.0, positionDeadZoneMM: 0.2)

    static let medium = StabilizationParams()

    static let high = StabilizationParams(
        minCutoffHz: 0.8, beta: 60.0, deadZoneDegrees: 0.05,
        restEnterDegPerSec: 1.5, restExitDegPerSec: 3.5, restDwellSeconds: 0.18,
        lockBreakDegrees: 0.2, positionMinCutoffHz: 0.6, positionDeadZoneMM: 1.0)

    var anyEnabled: Bool {
        oneEuroEnabled || deadZoneEnabled || hysteresisEnabled || lockEnabled || pixelSnapEnabled
    }
}
