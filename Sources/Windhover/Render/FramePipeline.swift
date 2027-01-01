import Foundation
import simd

struct RenderConfig: Equatable {
    var settings = Settings()
    var freezePose = false
    var recentreToken = 0
    var focusSlot = 0
    var displaySize = SIMD2<Double>(1920, 1200)
    var blank = false
}

struct FrameTiming {
    var now: Double
    var presentation: Double
}

struct ScreenSource {
    var textureSize = SIMD2<Double>(1, 1)
    var pointSize = SIMD2<Double>(1, 1)
}

struct FramePipeline {
    struct Result {
        var mappings = [ScreenMapping()]
        var mapping: ScreenMapping { mappings[0] }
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
        var turnedAway = 0.0
    }

    private var stabilizer = Stabilizer()
    private var anchor: Pose?
    private var frozen: Pose?
    private var snapTargets: [SIMD2<Double>?] = []
    private var recentreToken: Int?
    private var lastTime: Double?
    private var deferredSample: TrackerSample?
    private var lastRaw = Pose.identity
    private var hasPose = false
    private(set) var rawJitter = JitterMeter()
    private(set) var outputJitter = JitterMeter()

    mutating func prepare(config: RenderConfig, tracker: HeadTracker, textureSize: SIMD2<Double>,
                          pointSize: SIMD2<Double>, timing: FrameTiming) -> Result {
        prepare(config: config, tracker: tracker,
                screens: [ScreenSource(textureSize: textureSize, pointSize: pointSize)], timing: timing)
    }

    mutating func prepare(config: RenderConfig, tracker: HeadTracker, screens: [ScreenSource],
                          timing: FrameTiming) -> Result {
        let settings = config.settings
        let params = settings.activeStabilization
        var result = Result()
        var layouts = screens.map { Self.layout(for: $0, config: config) }
        let slots = ScreenArc.slots(count: layouts.count, mainIndex: settings.mainScreenIndex)
            .map { $0 - config.focusSlot }
        result.texelsPerPixel = 1 / layouts[0].pixelsPerTexel

        let dt = min(max(timing.now - (lastTime ?? timing.now - 1.0 / 120), 1.0 / 480), 0.1)
        lastTime = timing.now

        guard settings.trackingMode != .off, tracker.isOpen else {
            return headLocked(result, layouts: layouts)
        }
        let speed = Double(tracker.imuState().angularSpeed)
        result.headSpeed = speed
        result.prediction = prediction(settings: settings, params: params, speed: speed, timing: timing)

        let callStart = DispatchTime.now().uptimeNanoseconds
        let fresh = tracker.sample(prediction: result.prediction)
        result.poseCallSeconds = Double(DispatchTime.now().uptimeNanoseconds - callStart) / 1e9
        let sample = settings.latePoseSampling ? fresh : (deferredSample ?? fresh)
        deferredSample = fresh
        if let sample {
            lastRaw = sample.pose
            if settings.trackingMode == .threeDoF { lastRaw.position = .zero }
            result.trackerStable = sample.isStable
            hasPose = true
        }
        guard hasPose else { return headLocked(result, layouts: layouts) }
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
            snapTargets = []
        }
        var monitor = anchor ?? .identity
        for index in layouts.indices { layouts[index].upright = monitor.orientation }
        if settings.keepInView {
            monitor = ScreenArc.leashed(anchor: monitor, head: pose, layouts: layouts, slots: slots)
            for index in layouts.indices { layouts[index].upright = monitor.orientation }
        }
        let layout = layouts[0]
        result.pose = pose
        let step = ScreenArc.step(layout: layout)
        let poses = slots.map { ScreenArc.pose(base: monitor, slot: $0, step: step) }
        result.mappings = zip(poses, layouts).map { SceneGeometry.mapping(head: pose, anchor: $0, layout: $1) }

        let share = min(1, zip(poses, layouts).compactMap { screen, layout in
            SceneGeometry.projectedCentre(head: pose, anchor: screen, layout: layout)
                .map { SceneGeometry.visibleShare(centre: $0, layout: layout) }
        }.reduce(0, +))
        result.turnedAway = SceneGeometry.roomOpacity(visibleShare: share, threshold: settings.roomThreshold)

        let still = result.stabilizer.isResting || result.isFrozen
        if snapTargets.count != layouts.count { snapTargets = Array(repeating: nil, count: layouts.count) }
        for index in layouts.indices {
            if params.pixelSnapEnabled, still, result.mappings[index].isVisible,
               let snapped = result.mappings[index].snapped(at: layout.displayCentre, target: snapTargets[index]) {
                result.mappings[index] = snapped.mapping
                snapTargets[index] = snapped.target
                if index == 0 { result.isPixelSnapped = true }
            } else {
                snapTargets[index] = nil
            }
        }
        if let point = SceneGeometry.projectedCentre(head: lastRaw, anchor: monitor, layout: layout) {
            rawJitter.add(point)
        }
        if let point = SceneGeometry.projectedCentre(head: pose, anchor: monitor, layout: layout) {
            outputJitter.add(point)
        }
        return result
    }

    private static func layout(for screen: ScreenSource, config: RenderConfig) -> SceneLayout {
        let settings = config.settings
        var layout = SceneLayout()
        layout.displaySize = config.displaySize
        layout.diagonalFOVDegrees = settings.diagonalFOVDegrees
        layout.textureSize = screen.textureSize
        layout.pointSize = screen.pointSize
        layout.zoom = settings.effectiveZoom
        layout.distance = settings.distanceMetres
        layout.projection = settings.projection
        layout.rollCompensation = settings.rollCompensation
        return layout
    }

    private mutating func headLocked(_ base: Result, layouts: [SceneLayout]) -> Result {
        var result = base
        let mapping = SceneGeometry.headLocked(layout: layouts[0])
        result.mappings = Array(repeating: ScreenMapping(isVisible: false), count: layouts.count)
        result.mappings[0] = mapping.snapped(at: layouts[0].displayCentre)?.mapping ?? mapping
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
