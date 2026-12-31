import AppKit
import Metal
import Observation

enum OutputPhase: Equatable {
    case idle, starting, showing
    /// The glasses were unplugged while showing; output resumes when they return.
    case waitingForGlasses
}

/// App state and the commands behind the menu panel and the hot keys.
@MainActor
@Observable
final class AppModel {
    var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            SettingsStore.save(settings)
            settingsChanged(from: oldValue)
        }
    }
    var freezePose = false { didSet { pushConfig() } }
    private(set) var phase = OutputPhase.idle
    private(set) var glassesProductID: Int?
    private(set) var trackerInfo = TrackerInfo()
    private(set) var refreshRates: [Int] = []
    private(set) var diagnostics = DiagnosticsSnapshot()
    private(set) var gyroHistory: [Float] = []
    var lastError: String? {
        didSet { if let lastError { NSLog("LumaAnchor error: %@", lastError) } }
    }
    /// Set when Start failed because macOS has not let the app record the screen.
    var needsScreenPermission = false
    /// Whether macOS lets the app move other apps' windows off the glasses display.
    var canRescueWindows = WindowRescue.isAllowed
    var calibration = CalibrationState.idle
    var voiceProblem: String?
    var voiceHeard = ""
    @ObservationIgnored var isResumingCapture = false
    @ObservationIgnored var isWarmingUp = false
    @ObservationIgnored var camera: GlassesCamera?
    var cameraProblem: String?

    @ObservationIgnored let tracker = HeadTracker()
    @ObservationIgnored let trackerQueue = DispatchQueue(label: "lumaanchor.tracker")
    @ObservationIgnored var capture: ScreenCapture?
    @ObservationIgnored var presenter: GlassesPresenter?
    @ObservationIgnored var displaysArranged = false
    @ObservationIgnored var recentreToken = 0
    @ObservationIgnored private let monitor = GlassesMonitor()
    @ObservationIgnored private let hotKeys = HotKeys()
    @ObservationIgnored let voice = VoiceCommands()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var logTick = 0

    var glassesConnected: Bool { glassesProductID != nil }
    var isShowing: Bool { phase == .showing }

    init() {
        settings = SettingsStore.load()
        // The unit tests run inside a copy of the app. That copy must not take the shortcuts,
        // the microphone or the glasses away from the real one, or ask for permissions.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        monitor.onChange = { [weak self] product in self?.glassesChanged(product) }
        monitor.start()
        hotKeys.onAction = { [weak self] action in self?.perform(action) }
        hotKeys.onRelease = { [weak self] action in if action == .talk { self?.endTalk() } }
        registerHotKeys()
        setUpVoice()
        // `--start` begins showing at launch; `--log` writes the readings to the system log.
        if CommandLine.arguments.contains("--start") { Task { await start() } }
        // Release the glasses and put the displays back when the app quits.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    func toggleOutput() {
        if phase == .idle { Task { await start() } } else { stop() }
    }

    func recentre() {
        recentreToken += 1
        pushConfig()
    }

    /// Positive steps enlarge the monitor, 5% each. With the close-up on they change its size, 25% each.
    func zoom(by steps: Int) {
        let change = Double(steps) * 0.05
        if settings.magnifierOn {
            let change = Double(steps.signum()) * 0.25
            let range = Settings.magnifierRange
            settings.magnifierZoom = min(max(settings.magnifierZoom + change, range.lowerBound), range.upperBound)
        } else {
            let range = Settings.zoomRange
            settings.zoom = min(max(settings.zoom + change, range.lowerBound), range.upperBound)
        }
    }

    func resetToDefaults() {
        settings = Settings()
        freezePose = false
    }

    func perform(_ action: HotKeyAction) {
        switch action {
        case .recentre: recentre()
        case .zoomIn: zoom(by: 1)
        case .zoomOut: zoom(by: -1)
        case .toggleStabilization: settings.stabilizationEnabled.toggle()
        case .toggleMagnifier: settings.magnifierOn.toggle()
        case .talk: return beginTalk()
        case .emergencyStop: stop()
        }
        presenter?.flash(confirmation(for: action))
    }

    func pushConfig() {
        var config = RenderConfig()
        config.settings = settings
        config.freezePose = freezePose
        config.recentreToken = recentreToken
        config.blank = isWarmingUp
        if let screen = GlassesDisplay.find().flatMap(GlassesDisplay.screen(for:)) {
            config.displaySize = SIMD2(Double(screen.frame.width * screen.backingScaleFactor),
                                       Double(screen.frame.height * screen.backingScaleFactor))
        }
        presenter?.update(config)
    }

    func setPhase(_ newPhase: OutputPhase) {
        phase = newPhase
        if newPhase == .showing { startTimer() } else { stopTimer() }
    }

    func setTrackerInfo(_ info: TrackerInfo) { trackerInfo = info }

    func refreshDisplayInfo() {
        refreshRates = GlassesDisplay.find().map(GlassesDisplay.refreshRates(of:)) ?? []
    }

    private func glassesChanged(_ product: Int?) {
        glassesProductID = product
        refreshDisplayInfo()
        if product == nil, phase == .showing || phase == .starting {
            teardownOutput()
            setPhase(.waitingForGlasses)
        } else if product != nil, phase == .waitingForGlasses {
            Task { await resumeAfterReconnect() }
        }
    }

    private func settingsChanged(from old: Settings) {
        pushConfig()
        if settings.shortcuts != old.shortcuts { registerHotKeys() }
        if settings.voiceEnabled != old.voiceEnabled || settings.voiceLanguage != old.voiceLanguage
            || settings.voiceHoldToTalk != old.voiceHoldToTalk { syncVoice() }
        guard phase == .showing else { return }
        if settings.leanIn != old.leanIn, settings.fixedInRoom {
            settings.trackingMode = settings.leanIn ? .sixDoF : .threeDoF
            return
        }
        if settings.trackingMode != old.trackingMode { reopenTracker() }
        if settings.content != old.content || settings.captureScale != old.captureScale
            || settings.showCursor != old.showCursor || settings.effectiveZoom != old.effectiveZoom {
            Task { await syncCapture() }
        }
        if settings.showSurroundings != old.showSurroundings { syncCamera() }
        if settings.refreshRate != old.refreshRate { Task { await restartOutput() } }
    }

    private func registerHotKeys() {
        hotKeys.register(Dictionary(uniqueKeysWithValues: HotKeyAction.allCases.map { ($0, settings.combo(for: $0)) }))
    }

    private func startTimer() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollDiagnostics() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func pollDiagnostics() {
        guard let presenter else { return }
        diagnostics = presenter.diagnostics
        gyroHistory = tracker.isOpen ? tracker.gyroHistory(count: 300) : []
        if settings.showHUD { presenter.updateHUD(lines: diagnostics.overlayLines) }
        logTick += 1
        if logTick % 5 == 1 { rescueWindows() }
        if logTick % 10 == 0, settings.content == .desktop, capture?.isRunning == false {
            Task { await resumeCapture() }
        }
        if logTick % 10 == 0, CommandLine.arguments.contains("--log") {
            NSLog("LumaAnchor %@", diagnostics.overlayLines.joined(separator: " | "))
        }
    }
}
