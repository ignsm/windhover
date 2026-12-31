import AppKit

extension AppModel {
    /// What a shortcut just did, shown inside the glasses, where the control window may be out of sight.
    func confirmation(for action: HotKeyAction) -> String {
        switch action {
        case .recentre: "Recentered"
        case .zoomIn, .zoomOut, .toggleMagnifier:
            (settings.magnifierOn ? "Close-up " : "Size ") + "\(Int((settings.effectiveZoom * 100).rounded()))%"
        case .toggleStabilization: settings.stabilizationEnabled ? "Stabilization on" : "Stabilization off"
        case .emergencyStop: ""
        }
    }

    /// Starts a fresh copy of the app and quits this one; macOS applies a new
    /// Screen Recording permission only to a newly started app.
    func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-n", Bundle.main.bundlePath]
        try? process.run()
        NSApp.terminate(nil)
    }
}
