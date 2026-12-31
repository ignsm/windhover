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
