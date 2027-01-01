import Foundation

struct Settings: Codable, Equatable {
    var zoom = 1.0
    var screenCount = 1
    var mainScreenPosition = MainScreenPosition.centre
    var mainScreen = MainScreenSource.macCopy
    var magnifierOn = false
    var magnifierZoom = 1.5
    var trackingMode = TrackingMode.threeDoF
    var preset = StabilizationPreset.medium
    var customStabilization = StabilizationParams.medium
    var stabilizationEnabled = true
    var sampling = SamplingMode.bicubic
    var projection = ProjectionMode.flatPan
    var rollCompensation = false
    var keepInView = true
    var showSurroundings = false
    var showHands = false
    var handGestures = false
    var roomAfterHiddenShare = 0.35
    var leanIn = false {
        didSet { if fixedInRoom { trackingMode = leanIn ? .sixDoF : .threeDoF } }
    }
    var sharpness = 0.0
    var diagonalFOVDegrees = 52.0
    var predictionMode = PredictionMode.toPresentation
    var manualPredictionMs = 8.0
    var latePoseSampling = true
    var captureScale = CaptureScale.auto
    var showCursor = true
    var tiltDegrees = 0.0
    var glassesKeys = true
    var startsWhenConnected = true
    var recordsVoice = true
    var content = ContentSource.desktop
    var showHUD = false
    var manageMirroring = true
    var voiceEnabled = false
    var voiceLanguage = VoiceLanguage.preferred
    var voiceHoldToTalk = false
    var voiceWakeWord = ""
    var shortcuts: [String: KeyCombo] = [:]

    static let zoomRange = 0.25...1.0
    static let tiltRange = -15.0...15.0
    static let sharpnessWhenShrunk = 0.75
    static let roomAfterRange = 0.1...0.65
    static let maximumScreenCount = 1 + VirtualDisplays.maximumCount
    static let magnifierSteps = [1.25, 1.5, 1.75, 2.0]
    static let magnifierRange = 1.25...2.0
    static let referenceDistance = 2.0

    var effectiveZoom: Double { magnifierOn ? magnifierZoom : (isSeparate ? 1 : zoom) }

    var distanceMetres: Double { Self.referenceDistance / effectiveZoom }

    var screenDiagonalInches: Double {
        2 * Self.referenceDistance * tan(diagonalFOVDegrees * .pi / 360) / 0.0254
    }

    var fixedInRoom: Bool {
        get { trackingMode != .off }
        set { trackingMode = newValue ? (leanIn ? .sixDoF : .threeDoF) : .off }
    }

    func combo(for command: AppCommand) -> KeyCombo? {
        shortcuts[command.id] ?? command.defaultCombo
    }

    func shortcutLabel(for command: AppCommand) -> String {
        combo(for: command)?.label ?? "None"
    }

    var mainScreenIndex: Int {
        get {
            switch mainScreenPosition {
            case .left: 0
            case .centre: screenCount == 3 ? 1 : 0
            case .right: screenCount - 1
            }
        }
        set {
            mainScreenPosition = newValue <= 0 ? .left : (newValue >= screenCount - 1 ? .right : .centre)
        }
    }

    var screenSlots: [Int] { ScreenArc.slots(count: screenCount, mainIndex: mainScreenIndex) }

    var roomThreshold: Double {
        keepInView ? min(roomAfterHiddenShare, SceneGeometry.latestRoomThresholdOnLeash) : roomAfterHiddenShare
    }

    func sharpness(texelsPerPixel: Double) -> Double {
        texelsPerPixel > 1.05 ? max(sharpness, Self.sharpnessWhenShrunk) : sharpness
    }

    var showsRoom: Bool { showSurroundings && fixedInRoom }
    var usesHands: Bool { showHands || handGestures }
    var usesCamera: Bool { showsRoom || usesHands }

    struct CapturePlan: Equatable {
        var isDesktop: Bool
        var nativeScale: Bool
        var showCursor: Bool
    }

    var capturePlan: CapturePlan {
        let nativeScale: Bool
        switch captureScale {
        case .auto: nativeScale = abs(effectiveZoom - 1) > 0.02
        case .points: nativeScale = false
        case .native: nativeScale = true
        }
        return CapturePlan(isDesktop: content == .desktop, nativeScale: nativeScale, showCursor: showCursor)
    }

    var activeStabilization: StabilizationParams {
        stabilizationEnabled ? presetStabilization : .off
    }

    var presetStabilization: StabilizationParams {
        switch preset {
        case .off: return .off
        case .low: return .low
        case .medium: return .medium
        case .high: return .high
        case .custom: return customStabilization
        }
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let d = Settings()
        zoom = min(max(value(.zoom, d.zoom), Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        screenCount = min(max(value(.screenCount, d.screenCount), 1), Self.maximumScreenCount)
        mainScreenPosition = value(.mainScreenPosition, d.mainScreenPosition)
        mainScreen = value(.mainScreen, d.mainScreen)
        trackingMode = value(.trackingMode, d.trackingMode)
        preset = value(.preset, d.preset)
        leanIn = value(.leanIn, trackingMode == .sixDoF)
        customStabilization = value(.customStabilization, d.customStabilization)
        stabilizationEnabled = value(.stabilizationEnabled, d.stabilizationEnabled)
        sampling = value(.sampling, d.sampling)
        projection = value(.projection, d.projection)
        rollCompensation = value(.rollCompensation, d.rollCompensation)
        diagonalFOVDegrees = value(.diagonalFOVDegrees, d.diagonalFOVDegrees)
        predictionMode = value(.predictionMode, d.predictionMode)
        manualPredictionMs = value(.manualPredictionMs, d.manualPredictionMs)
        latePoseSampling = value(.latePoseSampling, d.latePoseSampling)
        captureScale = value(.captureScale, d.captureScale)
        showCursor = value(.showCursor, d.showCursor)
        tiltDegrees = min(max(value(.tiltDegrees, d.tiltDegrees), Self.tiltRange.lowerBound), Self.tiltRange.upperBound)
        glassesKeys = value(.glassesKeys, d.glassesKeys)
        startsWhenConnected = value(.startsWhenConnected, d.startsWhenConnected)
        recordsVoice = value(.recordsVoice, d.recordsVoice)
        content = value(.content, d.content)
        showHUD = value(.showHUD, d.showHUD)
        manageMirroring = value(.manageMirroring, d.manageMirroring)
        voiceEnabled = value(.voiceEnabled, d.voiceEnabled)
        voiceLanguage = value(.voiceLanguage, d.voiceLanguage)
        voiceHoldToTalk = value(.voiceHoldToTalk, d.voiceHoldToTalk)
        voiceWakeWord = value(.voiceWakeWord, d.voiceWakeWord)
        keepInView = value(.keepInView, d.keepInView)
        showSurroundings = value(.showSurroundings, d.showSurroundings)
        showHands = value(.showHands, d.showHands)
        handGestures = value(.handGestures, d.handGestures)
        roomAfterHiddenShare = min(max(value(.roomAfterHiddenShare, d.roomAfterHiddenShare), Self.roomAfterRange.lowerBound),
                                   Self.roomAfterRange.upperBound)
        magnifierOn = value(.magnifierOn, d.magnifierOn)
        let stored = value(.magnifierZoom, d.magnifierZoom)
        magnifierZoom = Self.magnifierSteps.min { abs($0 - stored) < abs($1 - stored) } ?? d.magnifierZoom
        sharpness = min(max(value(.sharpness, d.sharpness), 0), 1)
        shortcuts = value(.shortcuts, d.shortcuts)
        if preset == .off {
            preset = d.preset
            stabilizationEnabled = false
        }
    }
}

enum SettingsStore {
    private static let key = "settings.v2"

    static func load(from defaults: UserDefaults = .standard) -> Settings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(Settings.self, from: data) else { return Settings() }
        return settings
    }

    static func save(_ settings: Settings, to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }
}
