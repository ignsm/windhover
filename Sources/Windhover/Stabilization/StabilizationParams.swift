import Foundation

struct StabilizationParams: Codable, Equatable {
    var oneEuroEnabled = true
    var minCutoffHz = 1.5
    var beta = 80.0

    var deadZoneEnabled = true
    var deadZoneAuto = true
    var deadZoneDegrees = 0.03

    var hysteresisEnabled = true
    var restEnterDegPerSec = 1.0
    var restExitDegPerSec = 2.5
    var restDwellSeconds = 0.25

    var lockEnabled = true
    var lockBreakDegrees = 0.12

    var pixelSnapEnabled = true

    var adaptivePrediction = true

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

    static let restEnterRange = 0.2...5.0
    static let restExitRange = 0.5...11.0
    static let lockBreakRange = 0.03...0.6
}
