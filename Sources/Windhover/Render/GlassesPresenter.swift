import AppKit
import Metal
import os
import QuartzCore

final class GlassesPresenter {
    private let renderer: Renderer
    let tracker: HeadTracker
    let captures: [ScreenCapture]
    private let camera: GlassesCamera
    private let testPattern: MTLTexture?
    private let hud: HUDOverlay?
    private let recordingMark: MTLTexture?
    let handMask: HandMask?
    let aimMark: AimMark?
    private let pointer = OSAllocatedUnfairLock(uncheckedState: PointerMap())
    let recorder: FrameRecorder?
    private let config = OSAllocatedUnfairLock(initialState: RenderConfig())
    let published = OSAllocatedUnfairLock(initialState: DiagnosticsSnapshot())
    private let flashEnd = OSAllocatedUnfairLock(initialState: CFTimeInterval(0))

    private var window: NSWindow?
    private var metalLayer: CAMetalLayer?
    private var loop: RenderLoop?

    init(renderer: Renderer, tracker: HeadTracker, captures: [ScreenCapture], camera: GlassesCamera) {
        self.camera = camera
        self.renderer = renderer
        self.tracker = tracker
        self.captures = captures
        testPattern = TestPattern.makeTexture(device: renderer.device)
        hud = HUDOverlay(device: renderer.device)
        recordingMark = RecordingMark.makeTexture(device: renderer.device)
        recorder = FrameRecorder(device: renderer.device)
        handMask = HandMask(device: renderer.device)
        aimMark = AimMark(device: renderer.device)
    }

    var diagnostics: DiagnosticsSnapshot { published.withLock { $0 } }
    var pointerMap: PointerMap { pointer.withLockUnchecked { $0 } }

    var pixelSize: (width: Int, height: Int) {
        let size = config.withLock { $0.displaySize }
        return (Int(size.x), Int(size.y))
    }

    func update(_ newConfig: RenderConfig) {
        config.withLock { current in
            let displaySize = current.displaySize
            current = newConfig
            current.displaySize = displaySize
        }
    }

    func updateHUD(lines: [String]) {
        guard !isFlashing else { return }
        hud?.draw(lines: lines)
    }

    func flash(_ message: String) {
        hud?.draw(message: message)
        flashEnd.withLock { $0 = CACurrentMediaTime() + 1.2 }
    }

    private var isFlashing: Bool { flashEnd.withLock { $0 } > CACurrentMediaTime() }

    func show(on screen: NSScreen) {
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

        let displaySize = SIMD2(Double(layer.drawableSize.width), Double(layer.drawableSize.height))
        config.withLock { $0.displaySize = displaySize }
        loop = RenderLoop(layer: layer, framesPerSecond: Float(screen.maximumFramesPerSecond)) { [weak self] in
            self?.render($0, update: $1)
        }
    }

    func hide() {
        recorder?.stopRecording()
        loop?.stop()
        loop = nil
        window?.orderOut(nil)
        window = nil
        metalLayer = nil
    }

    private func render(_ loop: RenderLoop, update: CAMetalDisplayLink.Update) {
        let current = config.withLock { $0 }
        let start = CACurrentMediaTime()
        let showsDesktop = current.settings.content == .desktop
        let captured = showsDesktop ? captures.prefix(current.settings.screenCount).map(\.latestFrame) : [nil]
        let textures = showsDesktop ? captured.map { $0?.texture } : [testPattern]
        var sources = textures.enumerated().map { index, texture in
            let size = SIMD2(Double(texture?.width ?? 1), Double(texture?.height ?? 1))
            return ScreenSource(textureSize: size, pointSize: showsDesktop ? captures[index].pointSize : size)
        }
        for index in sources.indices.dropFirst() where textures[index] == nil { sources[index] = sources[0] }
        let result = loop.pipeline.prepare(
            config: current, tracker: tracker, screens: sources,
            timing: FrameTiming(now: start, presentation: update.targetPresentationTimestamp))

        var frame = Renderer.Frame()
        let tilt = radians(current.settings.tiltDegrees)
        let centre = SIMD2(Double(update.drawable.texture.width), Double(update.drawable.texture.height)) / 2
        frame.screens = zip(result.mappings, textures).map {
            Renderer.Screen(mapping: $0.tilted(by: tilt, around: centre), source: current.blank ? nil : $1)
        }
        var map = PointerMap(displaySize: centre * 2)
        if showsDesktop, !current.blank {
            map.screens = frame.screens.indices.map {
                PointerMap.Screen(mapping: frame.screens[$0].mapping, textureSize: sources[$0].textureSize,
                                  displayID: captures[$0].displayID)
            }
        }
        pointer.withLockUnchecked { $0 = map }
        frame.sampling = current.settings.sampling
        frame.sharpness = Float(current.settings.sharpness(texelsPerPixel: result.texelsPerPixel))
        let cutout = current.settings.showHands && !current.blank ? handMask?.cutout : nil
        let room = current.settings.showsRoom && !current.blank ? camera.latestFrame : nil
        frame.backdrop = cutout?.picture ?? room?.texture
        frame.backdropOpacity = current.settings.showsRoom ? Float(result.turnedAway) : 0
        frame.handMask = cutout?.region
        frame.personMask = cutout?.person
        guard let commandBuffer = renderer.commandQueue.makeCommandBuffer() else { return }
        let target = update.drawable.texture
        let clean = frame
        let showsHUD = current.settings.showHUD || isFlashing
        let level = showsHUD ? nil : aimMark?.texture(on: map)
        frame.hud = showsHUD ? hud?.texture : level?.texture ?? (recorder?.isRecording == true ? recordingMark : nil)
        if let level { frame.hudOrigin = level.origin }
        renderer.encode(frame, into: target, commandBuffer: commandBuffer)
        commandBuffer.addCompletedHandler { _ in _ = (captured, room) }
        commandBuffer.present(update.drawable)
        commandBuffer.commit()
        if let copy = recorder?.target(width: target.width, height: target.height, now: start),
           let extra = renderer.commandQueue.makeCommandBuffer() {
            renderer.encode(clean, into: copy.texture, commandBuffer: extra)
            extra.addCompletedHandler { [recorder] _ in
                _ = (captured, room)
                recorder?.finish(copy)
            }
            extra.commit()
        }

        loop.meter.add(frameStart: start, frameEnd: CACurrentMediaTime())
        if let rates = loop.meter.takeReading(now: start) {
            publish(result, jitter: (loop.pipeline.rawJitter.reading, loop.pipeline.outputJitter.reading), rates: rates,
                    textureSize: sources[0].textureSize)
        }
    }
}
