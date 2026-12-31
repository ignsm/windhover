import AppKit

extension AppModel {
    func startTimer() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollDiagnostics() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    func pollDiagnostics() {
        guard let presenter else { return }
        diagnostics = presenter.diagnostics
        gyroHistory = tracker.isOpen ? tracker.gyroHistory(count: 300) : []
        if settings.showHUD { presenter.updateHUD(lines: diagnostics.overlayLines) }
        logTick += 1
        if logTick % 5 == 1 { rescueWindows() }
        if logTick % 10 == 0, settings.content == .desktop, capture?.isRunning == false {
            Task { await resumeCapture() }
        }
        if logTick % 10 == 0, CommandLine.arguments.contains("--log") {
            NSLog("LumaAnchor %@", diagnostics.overlayLines.joined(separator: " | "))
        }
    }
}
