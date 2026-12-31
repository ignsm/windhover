import AppKit
import Metal

/// Starting, stopping and re-establishing the output on the glasses.
extension AppModel {
    func start() async {
        guard phase == .idle || phase == .waitingForGlasses else { return }
        lastError = nil
        needsScreenPermission = false
        if settings.content == .desktop, !CGPreflightScreenCaptureAccess() {
            // Asked before the displays are rearranged, so a refusal leaves them untouched.
            CGRequestScreenCaptureAccess()
            needsScreenPermission = true
            return
        }
        setPhase(.starting)
        do {
            guard glassesConnected, let glasses = GlassesDisplay.find() else { throw DisplayError.glassesDisplayMissing }
            guard let source = GlassesDisplay.sourceDisplay(excluding: glasses) else {
                throw DisplayError.sourceDisplayMissing
            }
            displaysArranged = true
            try GlassesDisplay.arrange(glasses: glasses, source: source, refreshRate: settings.refreshRate,
                                       manageMirroring: settings.manageMirroring)
            let screen = try await waitForScreen(of: glasses)
            let presenter = try makePresenter()
            try await openTracker()
            try await applyCapture()
            await waitForTrackerToSettle()
            guard phase == .starting else { return }
            // The first frames are drawn black: tracking and smoothing run, the screen is
            // centred on where the head really points, and only then does the picture appear.
            isWarmingUp = true
            recentre()
            presenter.show(on: screen, frameRate: settings.refreshRate)
            refreshDisplayInfo()
            try? await Task.sleep(for: .milliseconds(600))
            guard phase == .starting else { return }
            recentre()
            try? await Task.sleep(for: .milliseconds(50))
            isWarmingUp = false
            pushConfig()
            setPhase(.showing)
            syncCamera()
        } catch {
            teardownOutput()
            setPhase(.idle)
            lastError = error.localizedDescription
        }
    }

    func stop() {
        teardownOutput()
        setPhase(.idle)
    }

    func teardownOutput() {
        isWarmingUp = false
        camera?.stop()
        presenter?.hide()
        let capture = capture
        Task { await capture?.stop() }
        let tracker = tracker
        trackerQueue.async { tracker.close() }
        if displaysArranged {
            GlassesDisplay.restore()
            displaysArranged = false
        }
    }

    /// The display and the USB device come back at slightly different moments, so retry for a while.
    func resumeAfterReconnect() async {
        for _ in 0..<20 {
            try? await Task.sleep(for: .seconds(1))
            guard phase == .waitingForGlasses, glassesConnected else { return }
            guard GlassesDisplay.find() != nil else { continue }
            await start()
            if phase == .showing { return }
            guard phase == .idle else { return }
            setPhase(.waitingForGlasses)
        }
        if phase == .waitingForGlasses { setPhase(.idle) }
    }

    func restartOutput() async {
        guard phase == .showing else { return }
        stop()
        await start()
    }

    func makePresenter() throws -> GlassesPresenter {
        if let presenter { return presenter }
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw RendererError.setupFailed("This Mac has no Metal device.")
        }
        let renderer = try Renderer(device: device)
        let capture = ScreenCapture(device: device)
        capture.onStop = { [weak self] _ in
            Task { @MainActor in await self?.resumeCapture() }
        }
        let camera = GlassesCamera(device: device)
        let presenter = GlassesPresenter(renderer: renderer, tracker: tracker, capture: capture, camera: camera)
        self.capture = capture
        self.camera = camera
        self.presenter = presenter
        return presenter
    }

    func waitForScreen(of display: CGDirectDisplayID) async throws -> NSScreen {
        for _ in 0..<50 {
            if !GlassesDisplay.isMirrored(display), let screen = GlassesDisplay.screen(for: display) { return screen }
            try? await Task.sleep(for: .milliseconds(100))
        }
        throw GlassesDisplay.isMirrored(display) ? DisplayError.stillMirrored : DisplayError.glassesDisplayMissing
    }
}
