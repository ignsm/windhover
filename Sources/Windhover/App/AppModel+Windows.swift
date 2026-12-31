import AppKit

extension AppModel {
    func rescueWindows() {
        guard isShowing, let glasses = GlassesDisplay.find(),
              let source = GlassesDisplay.sourceDisplay(excluding: glasses) else { return }
        canRescueWindows = WindowRescue.isAllowed
        WindowRescue.moveWindows(from: CGDisplayBounds(glasses), to: CGDisplayBounds(source))
        guard let home = GlassesDisplay.screen(for: source), let away = GlassesDisplay.screen(for: glasses) else {
            return
        }
        for window in NSApp.windows where window.isVisible && window.level < .screenSaver
            && away.frame.contains(NSPoint(x: window.frame.midX, y: window.frame.midY)) {
            window.setFrameOrigin(NSPoint(x: home.visibleFrame.midX - window.frame.width / 2,
                                          y: home.visibleFrame.midY - window.frame.height / 2))
        }
    }

    func allowWindowRescue() {
        WindowRescue.askPermission()
    }

    func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-n", Bundle.main.bundlePath]
        try? process.run()
        NSApp.terminate(nil)
    }
}
