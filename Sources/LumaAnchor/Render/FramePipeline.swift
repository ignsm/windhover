import Foundation
import simd

/// What the render loop needs from the app; replaced as a whole on every change.
struct RenderConfig: Equatable {
    var settings = Settings()
    var freezePose = false
    /// Changes when the user asks to recentre.
    var recentreToken = 0
    var displaySize = SIMD2<Double>(1920, 1200)
    /// Draws black while tracking and smoothing warm up, so the picture first appears in its place.
    var blank = false
}

struct FrameTiming {
    /// Now and the time the frame reaches the display, both in seconds on the same clock.
    var now: Double
    var presentation: Double
}

/// Per-frame logic between the tracker and the renderer: pose sampling,
/// stabilisation, anchoring and the pixel mapping. Used by the live render
/// loop and by the self-test; touch it from one thread only.
struct FramePipeline {
    struct Result {
        var mapping = ScreenMapping()
        var rawPose = Pose.identity
        var pose = Pose.identity
        var stabilizer = Stabilizer.Output()
        var headSpeed = 0.0
        var prediction = 0.0
        var poseCallSeconds = 0.0
        var trackerActive = false
        var trackerStable = false
        var isFrozen = false
        var isPixelSnapped = false
        var texelsPerPixel = 1.0
        /// 0 while the monitor fills the view, 1 when the head has turned away from it.
        var turnedAway = 0.0
    }

    private var stabilizer = Stabilizer()
    private var anchor: Pose?
    private var frozen: Pose?
    private var snapTarget: SIMD2<Double>?
    private var recentreToken: Int?
    private var lastTime: Double?
    private var deferredSample: TrackerSample?
    private var lastRaw = Pose.identity
    private var hasPose = false
    private(set) var rawJitter = JitterMeter()
    private(set) var outputJitter = JitterMeter()

    mutating func reset() { self = FramePipeline() }

    mutating func prepare(config: RenderConfig, tracker: HeadTracker, textureSize: SIMD2<Double>,
                          pointSize: SIMD2<Double>, timing: FrameTiming) -> Result {
        let settings = config.settings
        let params = settings.activeStabilization
        var result = Result()
        var layout = SceneLayout()
        layout.displaySize = config.displaySize
        layout.diagonalFOVDegrees = settings.diagonalFOVDegrees
        layout.textureSize = textureSize
        layout.pointSize = pointSize
        layout.zoom = settings.effectiveZoom
        layout.distance = settings.distanceMetres
        layout.projection = settings.projection
        layout.rollCompensation = settings.rollCompensation
        result.texelsPerPixel = 1 / layout.pixelsPerTexel

        let dt = min(max(timing.now - (lastTime ?? timing.now - 1.0 / 120), 1.0 / 480), 0.1)
        lastTime = timing.now

        guard settings.trackingMode != .off, tracker.isOpen else {
            return headLocked(result, layout: layout)
        }
        let speed = Double(tracker.imuState().angularSpeed)
        result.headSpeed = speed
        result.prediction = prediction(settings: settings, params: params, speed: speed, timing: timing)

        let callStart = DispatchTime.now().uptimeNanoseconds
        let fresh = tracker.sample(prediction: result.prediction)
        result.poseCallSeconds = Double(DispatchTime.now().uptimeNanoseconds - callStart) / 1e9
        // Without late sampling the frame uses the pose read during the previous frame.
        let sample = settings.latePoseSampling ? fresh : (deferredSample ?? fresh)
        deferredSample = fresh
        if let sample {
            lastRaw = sample.pose
            if settings.trackingMode == .threeDoF { lastRaw.position = .zero }
            result.trackerStable = sample.isStable
            hasPose = true
        }
        // Until the tracker has given a real pose there is nothing to anchor to: centring on
        // a made-up one would leave the monitor far off once the real pose arrives.
        guard hasPose else { return headLocked(result, layout: layout) }
        result.trackerActive = true
        result.rawPose = lastRaw
        result.stabilizer = stabilizer.process(raw: lastRaw, speed: speed, dt: dt, params: params)
        var pose = result.stabilizer.pose

        if config.freezePose {
            frozen = frozen ?? pose
            pose = frozen ?? pose
        } else {
            frozen = nil
        }
        result.isFrozen = frozen != nil
        if anchor == nil || recentreToken != config.recentreToken {
            anchor = SceneGeometry.anchor(for: pose)
            recentreToken = config.recentreToken
            snapTarget = nil
        }
        // The anchor is the monitor's home and never moves; the leash only changes where it is drawn.
        var monitor = anchor ?? .identity
        if settings.keepInView {
            monitor = SceneGeometry.leashed(anchor: monitor, head: pose, layout: layout)
        }
        result.pose = pose
        result.mapping = SceneGeometry.mapping(head: pose, anchor: monitor, layout: layout)

        let drawnCentre = SceneGeometry.projectedCentre(head: pose, anchor: monitor, layout: layout)
        let share = drawnCentre.map { SceneGeometry.visibleShare(centre: $0, layout: layout) } ?? 0
        // The camera picture fades in between 80% and 55% of the monitor left in view.
        let away = min(max((0.8 - share) / 0.25, 0), 1)
        result.turnedAway = away * away * (3 - 2 * away)

        let still = result.stabilizer.isResting || result.isFrozen
        if params.pixelSnapEnabled, still, result.mapping.isVisible,
           let snapped = result.mapping.snapped(at: layout.displayCentre, target: snapTarget) {
            result.mapping = snapped.mapping
            snapTarget = snapped.target
            result.isPixelSnapped = true
        } else {
            snapTarget = nil
        }
        if let point = SceneGeometry.projectedCentre(head: lastRaw, anchor: monitor, layout: layout) {
            rawJitter.add(point)
        }
        if let point = SceneGeometry.projectedCentre(head: pose, anchor: monitor, layout: layout) {
            outputJitter.add(point)
        }
        return result
    }

    private mutating func headLocked(_ base: Result, layout: SceneLayout) -> Result {
        var result = base
        let mapping = SceneGeometry.headLocked(layout: layout)
        // A head-locked image is always placed on whole pixels.
        result.mapping = mapping.snapped(at: layout.displayCentre)?.mapping ?? mapping
        result.isPixelSnapped = true
        anchor = nil
        hasPose = false
        stabilizer.reset()
        rawJitter.reset()
        outputJitter.reset()
        return result
    }

    private func prediction(settings: Settings, params: StabilizationParams, speed: Double,
                            timing: FrameTiming) -> Double {
        var seconds: Double
        switch settings.predictionMode {
        case .off: seconds = 0
        case .toPresentation: seconds = min(max(timing.presentation - timing.now, 0), 0.05)
        case .manual: seconds = settings.manualPredictionMs / 1000
        }
        if params.adaptivePrediction { seconds *= Stabilizer.motionFactor(speed: speed, params: params) }
        return seconds
    }
}
