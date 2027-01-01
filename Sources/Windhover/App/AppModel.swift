import AppKit
import Observation

enum OutputPhase: Equatable {
    case idle, starting, showing, waitingForGlasses
}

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
    var recordingShortcut: AppCommand? { didSet { registerHotKeys() } }
    private(set) var phase = OutputPhase.idle
    var glassesProductID: Int?
    var diagnostics = DiagnosticsSnapshot()
    var gyroHistory: [Float] = []
    var lastError: String?
    var needsScreenPermission = false
    var canRescueWindows = WindowRescue.isAllowed
    var calibration = CalibrationState.idle
    var voiceProblem: String?
    var voiceHeard = ""
    var cameraProblem: String?
    var isRecording = false
    var handsInView: Int?
    private(set) var refusedShortcuts: Set<AppCommand> = []

    @ObservationIgnored let tracker = HeadTracker()
    @ObservationIgnored let trackerQueue = DispatchQueue(label: "windhover.tracker")
    @ObservationIgnored let voice = VoiceCommands()
    @ObservationIgnored var capture: ScreenCapture?
    @ObservationIgnored var extraCaptures: [ScreenCapture] = []
    @ObservationIgnored var arrangedSlots = [0]
    @ObservationIgnored let virtualDisplays = VirtualDisplays()
    @ObservationIgnored var camera: GlassesCamera?
    @ObservationIgnored var handTracker: HandTracker?
    @ObservationIgnored var hands = HandSession()
    @ObservationIgnored var focusSlot = 0
    @ObservationIgnored var handTilt = 0.0
    @ObservationIgnored var presenter: GlassesPresenter?
    @ObservationIgnored var session = 0
    @ObservationIgnored var recordingStart: Task<Void, Never>?
    @ObservationIgnored var autoStart: Task<Void, Never>?
    @ObservationIgnored var stoppedByOwner = false
    @ObservationIgnored var glassesLeftAt: Date?
    @ObservationIgnored var openedTrackingMode: TrackingMode?
    @ObservationIgnored var displaysArranged = false
    @ObservationIgnored var isWarmingUp = false
    @ObservationIgnored var isResumingCapture = false
    @ObservationIgnored var isAwaitingGlasses = false
    @ObservationIgnored var recentreToken = 0
    @ObservationIgnored var timer: Timer?
    @ObservationIgnored var pollCount = 0
    @ObservationIgnored var talkEnd: Task<Void, Never>?
    @ObservationIgnored var pointerWatch = PointerWatch()
    @ObservationIgnored var volumeBeforeMute: Int?
    @ObservationIgnored var isAdjustingLevel = false
    @ObservationIgnored let mediaKeys = MediaKeys()
    @ObservationIgnored private let monitor = GlassesMonitor()
    @ObservationIgnored private let hotKeys = HotKeys()

    var glassesConnected: Bool { glassesProductID != nil }
    var isShowing: Bool { phase == .showing }

    init() {
        settings = SettingsStore.load()
        guard !Self.isHostingTests else { return }
        monitor.onChange = { [weak self] product in self?.glassesChanged(product) }
        monitor.start()
        hotKeys.onPress = { [weak self] command in self?.perform(command) }
        hotKeys.onRelease = { [weak self] command in if command == .talk { self?.endTalk() } }
        registerHotKeys()
        setUpVoice()
        if CommandLine.arguments.contains("--start") { Task { await start() } }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.releaseGlassesBeforeExit() }
        }
    }

    private static var isHostingTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func toggleOutput() {
        if phase == .idle { Task { await start() } } else { stopByOwner() }
    }

    func stopByOwner() {
        stoppedByOwner = true
        stop()
    }

    func recentre() {
        recentreToken += 1
        focusSlot = 0
        handTilt = 0
        pushConfig()
    }

    func zoom(by steps: Int) {
        if settings.magnifierOn {
            let range = Settings.magnifierRange
            let next = settings.magnifierZoom + Double(steps.signum()) * 0.25
            settings.magnifierZoom = min(max(next, range.lowerBound), range.upperBound)
        } else {
            let range = Settings.zoomRange
            settings.zoom = min(max(settings.zoom + Double(steps) * 0.05, range.lowerBound), range.upperBound)
        }
    }

    func resetToDefaults() {
        settings = Settings()
        freezePose = false
    }

    func perform(_ command: AppCommand, zoomSteps: Int = 1) {
        switch command {
        case .recentre: recentre()
        case .zoomIn: zoom(by: zoomSteps)
        case .zoomOut: zoom(by: -zoomSteps)
        case .toggleStabilization: settings.stabilizationEnabled.toggle()
        case .toggleMagnifier: settings.magnifierOn.toggle()
        case .talk: beginTalk()
        case .screenshot: takeScreenshot()
        case .toggleRecording: toggleRecording()
        case .startRecording: setRecording(true)
        case .stopRecording: setRecording(false)
        case .stop: if phase != .idle { stopByOwner() }
        case .start: if phase == .idle { Task { await start() } }
        }
        if let message = confirmation(for: command) { presenter?.flash(message) }
    }

    func pushConfig() {
        var config = RenderConfig()
        config.settings = settings
        config.freezePose = freezePose
        config.recentreToken = recentreToken
        config.focusSlot = focusSlot
        if let zoom = hands.zoomPreview { config.settings.zoom = zoom }
        config.settings.tiltDegrees += hands.tiltPreview ?? handTilt
        config.blank = isWarmingUp
        presenter?.update(config)
    }

    func setPhase(_ newPhase: OutputPhase) {
        phase = newPhase
        if newPhase == .showing { startTimer() } else { stopTimer() }
        syncMediaKeys()
        syncHands()
    }

    func registerHotKeys() {
        guard recordingShortcut == nil else {
            hotKeys.register([:])
            return
        }
        var combos: [AppCommand: KeyCombo] = [:]
        for command in AppCommand.withShortcut { combos[command] = settings.combo(for: command) }
        refusedShortcuts = hotKeys.register(combos)
    }

    private func releaseGlassesBeforeExit() {
        stop()
        let closed = DispatchSemaphore(value: 0)
        trackerQueue.async { closed.signal() }
        _ = closed.wait(timeout: .now() + 2)
        presenter?.recorder?.waitUntilSaved(seconds: 4)
    }
}
