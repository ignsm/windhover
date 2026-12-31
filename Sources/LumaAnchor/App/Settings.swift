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
    var title: String { rawValue.capitalized }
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
    var title: String { self == .perspective ? "Perspective (true plane)" : "Flat pan (pixel-exact)" }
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
    var title: String { self == .desktop ? "Desktop" : "Test pattern" }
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
    var trackingMode = TrackingMode.threeDoF
    var preset = StabilizationPreset.medium
    var customStabilization = StabilizationParams.medium
    var stabilizationEnabled = true
    var refreshRate = 0
    var sampling = SamplingMode.bicubic
    var projection = ProjectionMode.perspective
    var rollCompensation = true
    var diagonalFOVDegrees = 52.0
    var virtualDistanceMetres = 1.5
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

    static let zoomRange = 0.5...2.0
    static let zoomStep = 0.05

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
        customStabilization = value(.customStabilization, d.customStabilization)
        stabilizationEnabled = value(.stabilizationEnabled, d.stabilizationEnabled)
        refreshRate = value(.refreshRate, d.refreshRate)
        sampling = value(.sampling, d.sampling)
        projection = value(.projection, d.projection)
        rollCompensation = value(.rollCompensation, d.rollCompensation)
        diagonalFOVDegrees = value(.diagonalFOVDegrees, d.diagonalFOVDegrees)
        virtualDistanceMetres = value(.virtualDistanceMetres, d.virtualDistanceMetres)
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
    }
}

enum SettingsStore {
    private static let key = "settings.v1"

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
