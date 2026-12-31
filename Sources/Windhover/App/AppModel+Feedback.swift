import Foundation

extension AppModel {
    func confirmation(for command: AppCommand) -> String? {
        switch command {
        case .recentre: "Recentered"
        case .zoomIn, .zoomOut, .toggleMagnifier:
            (settings.magnifierOn ? "Close-up " : "Size ") + "\(Int((settings.effectiveZoom * 100).rounded()))%"
        case .toggleStabilization: settings.stabilizationEnabled ? "Stabilization on" : "Stabilization off"
        case .stop, .start, .talk, .screenshot, .toggleRecording, .startRecording, .stopRecording: nil
        }
    }
}
