import Foundation

enum AppCommand: UInt32, CaseIterable, Identifiable {
    case recentre = 1, zoomIn, zoomOut, toggleStabilization, stop, toggleMagnifier, talk, start

    var id: String { String(rawValue) }

    var title: String {
        switch self {
        case .recentre: "Recenter"
        case .zoomIn: "Larger"
        case .zoomOut: "Smaller"
        case .toggleStabilization: "Stabilization on or off"
        case .stop: "Stop showing"
        case .toggleMagnifier: "Close-up on or off"
        case .talk: "Hold to speak a command"
        case .start: "Start showing"
        }
    }
}
