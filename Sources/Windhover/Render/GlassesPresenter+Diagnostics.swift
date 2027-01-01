import Foundation

extension GlassesPresenter {
    func publish(_ result: FramePipeline.Result, jitter: (raw: JitterMeter.Reading, output: JitterMeter.Reading),
                         rates: FrameMeter.Reading, textureSize: SIMD2<Double>) {
        var snapshot = DiagnosticsSnapshot()
        snapshot.framesPerSecond = rates.framesPerSecond
        snapshot.frameTimeMs = rates.meanWorkMs
        snapshot.worstFrameTimeMs = rates.worstIntervalMs
        snapshot.captureFramesPerSecond = Double(captures[0].takeFrameCount()) / rates.window
        snapshot.poseCallMs = result.poseCallSeconds * 1000
        snapshot.predictionMs = result.prediction * 1000
        snapshot.trackerActive = result.trackerActive
        snapshot.trackerStable = result.trackerStable
        snapshot.imuRateHz = result.trackerActive ? tracker.imuState().imuRate : 0
        snapshot.headSpeedDegPerSec = degrees(result.headSpeed)
        snapshot.rawAngles = Self.angles(result.rawPose)
        snapshot.filteredAngles = Self.angles(result.pose)
        snapshot.rawPositionMM = result.rawPose.position * 1000
        snapshot.filteredPositionMM = result.pose.position * 1000
        snapshot.rawJitter = jitter.raw
        snapshot.outputJitter = jitter.output
        snapshot.isResting = result.stabilizer.isResting
        snapshot.isLocked = result.stabilizer.isLocked
        snapshot.isFrozen = result.isFrozen
        snapshot.isPixelSnapped = result.isPixelSnapped
        snapshot.deadZoneDegrees = degrees(result.stabilizer.deadZoneRadians)
        snapshot.restNoiseDegrees = degrees(result.stabilizer.restNoiseRadians)
        snapshot.sourcePixels = textureSize
        snapshot.texelsPerPixel = result.texelsPerPixel
        let reading = snapshot
        published.withLock { $0 = reading }
    }

    private static func angles(_ pose: Pose) -> SIMD3<Double> {
        SIMD3(degrees(pose.orientation.yaw), degrees(pose.orientation.pitch), degrees(pose.orientation.roll))
    }
}
