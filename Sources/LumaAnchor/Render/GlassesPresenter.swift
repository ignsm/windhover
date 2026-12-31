import AppKit
import Metal
import os
import QuartzCore

/// Full-screen output on the glasses display. Frames are driven by the
/// display's own refresh through CAMetalDisplayLink on a dedicated thread;
/// the head pose is read inside the callback, right before encoding.
final class GlassesPresenter: NSObject, CAMetalDisplayLinkDelegate {
    private let renderer: Renderer
    private let tracker: HeadTracker
    private let capture: ScreenCapture
    private let camera: GlassesCamera
    private let testPattern: MTLTexture?
    private let hud: HUDOverlay?
    private let config = OSAllocatedUnfairLock(initialState: RenderConfig())
    private let published = OSAllocatedUnfairLock(initialState: DiagnosticsSnapshot())
    private let running = OSAllocatedUnfairLock(initialState: false)
    private let flashEnd = OSAllocatedUnfairLock(initialState: CFTimeInterval(0))

    private var window: NSWindow?
    private var metalLayer: CAMetalLayer?
    private var thread: Thread?

    // Render-thread state.
    private var pipeline = FramePipeline()
    private var meter = FrameMeter()

    init(renderer: Renderer, tracker: HeadTracker, capture: ScreenCapture, camera: GlassesCamera) {
        self.camera = camera
        self.renderer = renderer
        self.tracker = tracker
        self.capture = capture
        testPattern = TestPattern.makeTexture(device: renderer.device)
        hud = HUDOverlay(device: renderer.device)
    }

    var isShowing: Bool { window != nil }
    var diagnostics: DiagnosticsSnapshot { published.withLock { $0 } }

    func update(_ newConfig: RenderConfig) {
        config.withLock { $0 = newConfig }
    }

    func updateHUD(lines: [String]) {
        guard !isFlashing else { return }
        hud?.draw(lines: lines)
    }

    /// Shows a short message inside the glasses for about a second.
    func flash(_ message: String) {
        hud?.draw(message: message)
        flashEnd.withLock { $0 = CACurrentMediaTime() + 1.2 }
    }

    private var isFlashing: Bool { flashEnd.withLock { $0 } > CACurrentMediaTime() }

    /// Opens the output window on `screen`. `frameRate` 0 follows the display.
    func show(on screen: NSScreen, frameRate: Int) {
        hide()
        let layer = CAMetalLayer()
        layer.device = renderer.device
        layer.pixelFormat = Renderer.pixelFormat
        layer.framebufferOnly = true
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.isOpaque = true
        let scale = screen.backingScaleFactor
        layer.contentsScale = scale
        layer.drawableSize = CGSize(width: screen.frame.width * scale, height: screen.frame.height * scale)

        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        view.layer = layer
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = .screenSaver
        window.isOpaque = true
        window.backgroundColor = .black
        window.ignoresMouseEvents = true
        window.sharingType = .none
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.contentView = view
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        self.window = window
        metalLayer = layer

        var current = config.withLock { $0 }
        current.displaySize = SIMD2(Double(layer.drawableSize.width), Double(layer.drawableSize.height))
        update(current)

        running.withLock { $0 = true }
        let maximum = Float(screen.maximumFramesPerSecond)
        let preferred = frameRate > 0 ? min(Float(frameRate), maximum) : maximum
        let thread = Thread { [weak self] in
            guard let self else { return }
            let link = CAMetalDisplayLink(metalLayer: layer)
            link.delegate = self
            link.preferredFrameLatency = 1
            link.preferredFrameRateRange = CAFrameRateRange(minimum: preferred, maximum: preferred, preferred: preferred)
            link.add(to: .current, forMode: .default)
            while self.running.withLock({ $0 }) {
                RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
            }
            link.invalidate()
        }
        thread.name = "lumaanchor.render"
        thread.qualityOfService = .userInteractive
        thread.start()
        self.thread = thread
    }

    func hide() {
        running.withLock { $0 = false }
        thread = nil
        window?.orderOut(nil)
        window = nil
        metalLayer = nil
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        guard running.withLock({ $0 }) else { return }
        let current = config.withLock { $0 }
        let start = CACurrentMediaTime()
        let captured = current.settings.content == .desktop ? capture.latestFrame : nil
        let source = current.settings.content == .testPattern ? testPattern : captured?.texture
        let textureSize = SIMD2(Double(source?.width ?? 1), Double(source?.height ?? 1))
        let pointSize = current.settings.content == .testPattern ? textureSize : capture.pointSize

        let result = pipeline.prepare(
            config: current, tracker: tracker, textureSize: textureSize, pointSize: pointSize,
            timing: FrameTiming(now: start, presentation: update.targetPresentationTimestamp))

        var frame = Renderer.Frame()
        frame.mapping = result.mapping
        frame.source = current.blank ? nil : source
        frame.sampling = current.settings.sampling
        frame.sharpness = Float(current.settings.sharpness)
        frame.hud = current.settings.showHUD || isFlashing ? hud?.texture : nil
        let room = current.settings.showSurroundings && !current.blank ? camera.latestFrame : nil
        frame.backdrop = room?.texture
        frame.backdropOpacity = Float(result.turnedAway)
        guard let commandBuffer = renderer.commandQueue.makeCommandBuffer() else { return }
        renderer.encode(frame, into: update.drawable.texture, commandBuffer: commandBuffer)
        commandBuffer.addCompletedHandler { _ in _ = (captured, room) }
        commandBuffer.present(update.drawable)
        commandBuffer.commit()

        meter.add(frameStart: start, frameEnd: CACurrentMediaTime())
        if let rates = meter.takeReading(now: start) {
            publish(result, rates: rates, textureSize: textureSize)
        }
    }

    private func publish(_ result: FramePipeline.Result, rates: FrameMeter.Reading, textureSize: SIMD2<Double>) {
        var snapshot = DiagnosticsSnapshot()
        snapshot.framesPerSecond = rates.framesPerSecond
        snapshot.frameTimeMs = rates.meanWorkMs
        snapshot.worstFrameTimeMs = rates.worstIntervalMs
        snapshot.captureFramesPerSecond = Double(capture.takeFrameCount()) / rates.window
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
        snapshot.rawJitter = pipeline.rawJitter.reading
        snapshot.outputJitter = pipeline.outputJitter.reading
        snapshot.isResting = result.stabilizer.isResting
        snapshot.isLocked = result.stabilizer.isLocked
        snapshot.isFrozen = result.isFrozen
        snapshot.isPixelSnapped = result.isPixelSnapped
        snapshot.deadZoneDegrees = degrees(result.stabilizer.deadZoneRadians)
        snapshot.restNoiseDegrees = degrees(result.stabilizer.restNoiseRadians)
        snapshot.sourcePixels = textureSize
        snapshot.texelsPerPixel = result.texelsPerPixel
        published.withLock { $0 = snapshot }
    }

    private static func angles(_ pose: Pose) -> SIMD3<Double> {
        SIMD3(degrees(pose.orientation.yaw), degrees(pose.orientation.pitch), degrees(pose.orientation.roll))
    }
}
