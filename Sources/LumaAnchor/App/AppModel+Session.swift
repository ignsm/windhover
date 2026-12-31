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

    /// A freshly started tracker spends its first moments aligning to gravity, and a
    /// centre taken then ends up off to one side. Waits until the reported orientation
    /// stops drifting while the gyroscope says the head is still, three seconds at most.
    private func waitForTrackerToSettle() async {
        guard settings.trackingMode != .off, tracker.isOpen else { return }
        var previous = tracker.sample(prediction: 0)?.pose.orientation
        var calmChecks = 0
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(100))
            guard phase == .starting else { return }
            guard let current = tracker.sample(prediction: 0)?.pose.orientation else {
                calmChecks = 0
                continue
            }
            let drift = degrees(previous?.angle(to: current) ?? .pi)
            let headMotion = degrees(Double(tracker.imuState().angularSpeed)) * 0.1
            calmChecks = drift < headMotion + 0.05 ? calmChecks + 1 : 0
            previous = current
            if calmChecks >= 4 { return }
        }
    }

    /// After the tracker is reopened while showing: recentre at once and again when it has settled.
    private func recentreWhenSettled() {
        recentre()
        Task {
            for delay in [0.5, 1.0] {
                try? await Task.sleep(for: .seconds(delay))
                guard isShowing else { return }
                recentre()
            }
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

    func reopenTracker() {
        Task {
            do {
                try await openTracker()
                recentreWhenSettled()
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    func syncCapture() async {
        do {
            try await applyCapture()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// macOS can end a screen capture by itself, after a display change or from its own
    /// sharing menu. The picture would freeze on the last frame, so capturing starts again.
    func resumeCapture() async {
        guard !isResumingCapture else { return }
        isResumingCapture = true
        defer { isResumingCapture = false }
        for attempt in 0..<10 {
            guard isShowing, settings.content == .desktop else { return }
            do {
                try await applyCapture()
                lastError = nil
                return
            } catch {
                if attempt == 9 { lastError = error.localizedDescription }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func restartOutput() async {
        guard phase == .showing else { return }
        stop()
        await start()
    }

    private func makePresenter() throws -> GlassesPresenter {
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

    private func waitForScreen(of display: CGDirectDisplayID) async throws -> NSScreen {
        for _ in 0..<50 {
            if !GlassesDisplay.isMirrored(display), let screen = GlassesDisplay.screen(for: display) { return screen }
            try? await Task.sleep(for: .milliseconds(100))
        }
        throw GlassesDisplay.isMirrored(display) ? DisplayError.stillMirrored : DisplayError.glassesDisplayMissing
    }

    private func openTracker() async throws {
        let tracker = tracker
        guard settings.trackingMode != .off, let product = glassesProductID else {
            trackerQueue.async { tracker.close() }
            return
        }
        let sixDoF = settings.trackingMode == .sixDoF
        let info: TrackerInfo = try await withCheckedThrowingContinuation { continuation in
            trackerQueue.async {
                do {
                    try tracker.open(productID: product, sixDoF: sixDoF)
                    continuation.resume(returning: tracker.info)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        setTrackerInfo(info)
    }

    private func applyCapture() async throws {
        guard let capture else { return }
        guard settings.content == .desktop else {
            await capture.stop()
            return
        }
        guard let glasses = GlassesDisplay.find(), let source = GlassesDisplay.sourceDisplay(excluding: glasses) else {
            throw DisplayError.sourceDisplayMissing
        }
        let native: Bool
        switch settings.captureScale {
        // At 100% one point maps to one glasses pixel; any other zoom resamples,
        // and resampling from native pixels keeps more detail.
        case .auto: native = abs(settings.effectiveZoom - 1) > 0.02
        case .points: native = false
        case .native: native = true
        }
        let options = ScreenCapture.Options(displayID: source, nativeScale: native, showCursor: settings.showCursor,
                                            framesPerSecond: 120)
        guard capture.options != options else { return }
        try await capture.apply(options)
    }
}
