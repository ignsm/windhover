import Foundation

/// One reading of the render loop, published a few times a second for the UI.
struct DiagnosticsSnapshot: Equatable {
    var framesPerSecond = 0.0
    var frameTimeMs = 0.0
    var worstFrameTimeMs = 0.0
    var poseCallMs = 0.0
    var predictionMs = 0.0

    var trackerActive = false
    var trackerStable = false
    var imuRateHz = 0.0
    var headSpeedDegPerSec = 0.0

    /// Yaw, pitch, roll in degrees and position in millimetres.
    var rawAngles = SIMD3<Double>(repeating: 0)
    var filteredAngles = SIMD3<Double>(repeating: 0)
    var rawPositionMM = SIMD3<Double>(repeating: 0)
    var filteredPositionMM = SIMD3<Double>(repeating: 0)

    var rawJitter = JitterMeter.Reading()
    var outputJitter = JitterMeter.Reading()
    var isResting = false
    var isLocked = false
    var isFrozen = false
    var isPixelSnapped = false
    var deadZoneDegrees = 0.0
    var restNoiseDegrees = 0.0

    var captureFramesPerSecond = 0.0
    var sourcePixels = SIMD2<Double>(repeating: 0)
    var texelsPerPixel = 0.0
}

extension DiagnosticsSnapshot {
    /// Short lines for the in-glasses overlay.
    var overlayLines: [String] {
        let state = isFrozen ? "FROZEN" : isLocked ? "LOCKED" : isResting ? "REST" : "MOTION"
        return [
            String(format: "%.0f fps  %.2f ms (max %.2f)  capture %.0f fps", framesPerSecond, frameTimeMs,
                   worstFrameTimeMs, captureFramesPerSecond),
            String(format: "jitter raw %.2f px rms / %.2f p-p   out %.2f / %.2f   %@", rawJitter.rms,
                   rawJitter.peakToPeak, outputJitter.rms, outputJitter.peakToPeak, state),
            String(format: "head %.2f deg/s  noise %.4f deg  dead zone %.4f deg  predict %.1f ms%@",
                   headSpeedDegPerSec, restNoiseDegrees, deadZoneDegrees, predictionMs,
                   isPixelSnapped ? "  SNAP" : ""),
            String(format: "raw  y %+.3f p %+.3f r %+.3f   out  y %+.3f p %+.3f r %+.3f", rawAngles.x, rawAngles.y,
                   rawAngles.z, filteredAngles.x, filteredAngles.y, filteredAngles.z),
        ]
    }
}
