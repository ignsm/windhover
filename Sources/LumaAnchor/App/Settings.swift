import Foundation

enum TrackingMode: String, Codable, CaseIterable, Identifiable {
    case off, threeDoF, sixDoF
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: "Off"
        case .threeDoF: "3DoF"
        case .sixDoF: "6DoF"
        }
    }
}

enum StabilizationPreset: String, Codable, CaseIterable, Identifiable {
    case off, low, medium, high, custom
    var id: String { rawValue }
    var title: String { self == .custom ? "Tuned to me" : rawValue.capitalized }
    /// Strengths offered in the window; switching stabilization off is a separate switch.
    static let strengths: [StabilizationPreset] = [.low, .medium, .high, .custom]
}

enum SamplingMode: Int, Codable, CaseIterable, Identifiable {
    case nearest, bilinear, sharpBilinear, bicubic, mipmapped
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .nearest: "Nearest"
        case .bilinear: "Bilinear"
        case .sharpBilinear: "Sharp bilinear"
        case .bicubic: "Bicubic (Catmull-Rom)"
        case .mipmapped: "Trilinear mipmaps + anisotropic"
        }
    }
}

enum ProjectionMode: String, Codable, CaseIterable, Identifiable {
    case perspective, flatPan
    var id: String { rawValue }
    var title: String { self == .perspective ? "True perspective" : "Sharpest" }
}

enum CaptureScale: String, Codable, CaseIterable, Identifiable {
    case auto, points, native
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "Auto"
        case .points: "1x (points)"
        case .native: "Native pixels"
        }
    }
}

enum ContentSource: String, Codable, CaseIterable, Identifiable {
    case desktop, testPattern
    var id: String { rawValue }
    var title: String { self == .desktop ? "Desktop" : "Test chart" }
}

enum PredictionMode: String, Codable, CaseIterable, Identifiable {
    case off, toPresentation, manual
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: "Off"
        case .toPresentation: "To frame presentation"
        case .manual: "Manual"
        }
    }
}

struct Settings: Codable, Equatable {
    var zoom = 1.0
    var magnifierOn = false
    var magnifierZoom = 1.5
    var trackingMode = TrackingMode.threeDoF
    var preset = StabilizationPreset.medium
    var customStabilization = StabilizationParams.medium
    var stabilizationEnabled = true
    var refreshRate = 0
    var sampling = SamplingMode.bicubic
    var projection = ProjectionMode.flatPan
    var rollCompensation = false
    var keepInView = true
    /// Whether a room-fixed screen also follows leaning in and out (6DoF).
    var leanIn = false
    var sharpness = 0.0
    var diagonalFOVDegrees = 52.0
    var predictionMode = PredictionMode.toPresentation
    var manualPredictionMs = 8.0
    var latePoseSampling = true
    var captureScale = CaptureScale.auto
    var showCursor = true
    var content = ContentSource.desktop
    var showHUD = false
    var manageMirroring = true
    var voiceEnabled = false
    var voiceLanguage = VoiceLanguage.preferred
    /// Listen only while the talk shortcut is held, instead of all the time.
    var voiceHoldToTalk = false
    /// Custom shortcuts by `HotKeyAction.id`; actions without an entry use their default.
    var shortcuts: [String: KeyCombo] = [:]

    /// Size of the monitor; 1.0 shows one desktop point on one glasses pixel.
    static let zoomRange = 0.25...1.0
    static let magnifierSteps = [1.25, 1.5, 1.75, 2.0]
    static let magnifierRange = 1.25...2.0
    /// Distance at which the monitor has 100% size.
    static let referenceDistance = 2.0

    /// Size actually shown: the magnifier, while on, replaces the normal size.
    var effectiveZoom: Double { magnifierOn ? magnifierZoom : zoom }

    /// The monitor has a fixed size in the room; a smaller picture means it stands farther away.
    var distanceMetres: Double { Self.referenceDistance / effectiveZoom }

    /// The screen either stays where it was put in the room or is fixed to the head.
    var fixedInRoom: Bool {
        get { trackingMode != .off }
        set { trackingMode = newValue ? (leanIn ? .sixDoF : .threeDoF) : .off }
    }

    func combo(for action: HotKeyAction) -> KeyCombo {
        shortcuts[action.id] ?? action.defaultCombo
    }

    var activeStabilization: StabilizationParams {
        stabilizationEnabled ? presetStabilization : .off
    }

    /// Parameters of the chosen preset, whether or not stabilisation is switched on.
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

    // Tolerates settings saved by an older build: missing keys keep defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let d = Settings()
        zoom = min(max(value(.zoom, d.zoom), Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        trackingMode = value(.trackingMode, d.trackingMode)
        preset = value(.preset, d.preset)
        leanIn = value(.leanIn, trackingMode == .sixDoF)
        customStabilization = value(.customStabilization, d.customStabilization)
        stabilizationEnabled = value(.stabilizationEnabled, d.stabilizationEnabled)
        refreshRate = value(.refreshRate, d.refreshRate)
        sampling = value(.sampling, d.sampling)
        projection = value(.projection, d.projection)
        rollCompensation = value(.rollCompensation, d.rollCompensation)
        diagonalFOVDegrees = value(.diagonalFOVDegrees, d.diagonalFOVDegrees)
        predictionMode = value(.predictionMode, d.predictionMode)
        manualPredictionMs = value(.manualPredictionMs, d.manualPredictionMs)
        latePoseSampling = value(.latePoseSampling, d.latePoseSampling)
        captureScale = value(.captureScale, d.captureScale)
        showCursor = value(.showCursor, d.showCursor)
        content = value(.content, d.content)
        showHUD = value(.showHUD, d.showHUD)
        manageMirroring = value(.manageMirroring, d.manageMirroring)
        voiceEnabled = value(.voiceEnabled, d.voiceEnabled)
        voiceLanguage = value(.voiceLanguage, d.voiceLanguage)
        voiceHoldToTalk = value(.voiceHoldToTalk, d.voiceHoldToTalk)
        keepInView = value(.keepInView, d.keepInView)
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
