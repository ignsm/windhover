import AppKit
import Metal

enum StartOutcome {
    case started, failed, cancelled
}

extension AppModel {
    @discardableResult
    func start() async -> StartOutcome {
        guard phase == .idle || phase == .waitingForGlasses else { return .cancelled }
        lastError = nil
        needsScreenPermission = false
        if settings.content == .desktop, !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            needsScreenPermission = true
            return .failed
        }
        session += 1
        let mine = session
        setPhase(.starting)
        do {
            try await bringUp(session: mine)
            return .started
        } catch {
            guard mine == session else { return .cancelled }
            teardownOutput()
            setPhase(.idle)
            lastError = error.localizedDescription
            return .failed
        }
    }

    private func bringUp(session mine: Int) async throws {
        guard glassesConnected, let glasses = GlassesDisplay.find() else { throw DisplayError.glassesDisplayMissing }
        guard let source = GlassesDisplay.sourceDisplay(excluding: glasses) else {
            throw DisplayError.sourceDisplayMissing
        }
        displaysArranged = true
        let slots = settings.screenSlots
        arrangedSlots = slots
        try GlassesDisplay.stopMirroring(of: [glasses, source], allowed: settings.manageMirroring)
        let extras = try await virtualDisplays.create(count: slots.count - 1, matching: source)
        try stillCurrent(mine)
        try GlassesDisplay.arrange(glasses: glasses, source: source, extras: extras,
                                   slots: slots, manageMirroring: settings.manageMirroring)
        let screen = try await waitForScreen(of: glasses, session: mine)
        try stillCurrent(mine)
        let presenter = try makePresenter()
        try await openTracker()
        try stillCurrent(mine)
        try await applyCapture()
        try stillCurrent(mine)
        await waitForTrackerToSettle(session: mine)
        try stillCurrent(mine)

        isWarmingUp = true
        recentre()
        presenter.show(on: GlassesDisplay.screen(for: glasses) ?? screen)
        try? await Task.sleep(for: .milliseconds(600))
        try stillCurrent(mine)
        recentre()
        try? await Task.sleep(for: .milliseconds(50))
        try stillCurrent(mine)
        isWarmingUp = false
        pushConfig()
        setPhase(.showing)
        recentreOnceTheGlassesAreOn(session: mine)
        await applySettingsChangedWhileStarting()
    }

    private func stillCurrent(_ mine: Int) throws {
        if mine != session { throw CancellationError() }
    }

    func stop() {
        teardownOutput()
        setPhase(.idle)
    }

    func teardownOutput() {
        session += 1
        isWarmingUp = false
        camera?.stop()
        presenter?.hide()
        let captures = [capture].compactMap { $0 } + extraCaptures
        Task { for capture in captures { await capture.stop() } }
        closeTracker()
        virtualDisplays.removeAll()
        if displaysArranged {
            GlassesDisplay.restore()
            displaysArranged = false
        }
    }

    func resumeAfterReconnect() async {
        guard !isAwaitingGlasses else { return }
        isAwaitingGlasses = true
        defer { isAwaitingGlasses = false }
        for _ in 0..<20 {
            try? await Task.sleep(for: .seconds(1))
            guard phase == .waitingForGlasses, glassesConnected else { return }
            guard GlassesDisplay.find() != nil else { continue }
            if await start() == .failed {
                setPhase(.waitingForGlasses)
            } else if phase != .waitingForGlasses {
                return
            }
        }
        if phase == .waitingForGlasses { setPhase(.idle) }
    }

    private func makePresenter() throws -> GlassesPresenter {
        if let presenter { return presenter }
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw RendererError.setupFailed("This Mac has no Metal device.")
        }
        let renderer = try Renderer(device: device)
        let captures = (0..<Settings.maximumScreenCount).map { _ in ScreenCapture(device: device) }
        for capture in captures {
            capture.onStop = { [weak self] in
                Task { @MainActor in await self?.resumeCapture() }
            }
        }
        let camera = GlassesCamera(device: device)
        let presenter = GlassesPresenter(renderer: renderer, tracker: tracker, captures: captures, camera: camera)
        capture = captures[0]
        extraCaptures = Array(captures.dropFirst())
        self.camera = camera
        self.presenter = presenter
        return presenter
    }

    private func waitForScreen(of display: CGDirectDisplayID, session mine: Int) async throws -> NSScreen {
        for _ in 0..<50 {
            try stillCurrent(mine)
            if !GlassesDisplay.isMirrored(display), let screen = GlassesDisplay.screen(for: display) { return screen }
            try? await Task.sleep(for: .milliseconds(100))
        }
        throw GlassesDisplay.isMirrored(display) ? DisplayError.stillMirrored : DisplayError.glassesDisplayMissing
    }
}
