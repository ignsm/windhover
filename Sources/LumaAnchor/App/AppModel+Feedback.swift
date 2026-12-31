import AppKit

extension AppModel {
    /// Returns windows that landed on the glasses display to the Mac display.
    func rescueWindows() {
        guard isShowing, let glasses = GlassesDisplay.find(),
              let source = GlassesDisplay.sourceDisplay(excluding: glasses) else { return }
        canRescueWindows = WindowRescue.isAllowed
        let target = CGDisplayBounds(source)
        WindowRescue.moveWindows(from: CGDisplayBounds(glasses), to: target)
        guard let home = GlassesDisplay.screen(for: source), let away = GlassesDisplay.screen(for: glasses) else {
            return
        }
        // Only the app's own control windows whose centre is on the glasses display are brought back.
        for window in NSApp.windows where window.isVisible && window.level < .screenSaver
            && away.frame.contains(NSPoint(x: window.frame.midX, y: window.frame.midY)) {
            window.setFrameOrigin(NSPoint(x: home.visibleFrame.midX - window.frame.width / 2,
                                          y: home.visibleFrame.midY - window.frame.height / 2))
        }
    }

    func allowWindowRescue() {
        WindowRescue.askPermission()
    }

    /// What a shortcut just did, shown inside the glasses, where the control window may be out of sight.
    func confirmation(for action: HotKeyAction) -> String {
        switch action {
        case .recentre: "Recentered"
        case .zoomIn, .zoomOut, .toggleMagnifier:
            (settings.magnifierOn ? "Close-up " : "Size ") + "\(Int((settings.effectiveZoom * 100).rounded()))%"
        case .toggleStabilization: settings.stabilizationEnabled ? "Stabilization on" : "Stabilization off"
        case .emergencyStop, .talk: ""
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
