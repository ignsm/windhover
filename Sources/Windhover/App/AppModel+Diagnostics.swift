import AppKit

extension AppModel {
    func startTimer() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        guard let presenter else { return }
        diagnostics = presenter.diagnostics
        gyroHistory = tracker.isOpen ? tracker.gyroHistory(count: 300) : []
        if settings.showHUD { presenter.updateHUD(lines: diagnostics.overlayLines) }
        pollHands()
        pollCount += 1
        if pollCount % 5 == 1 {
            rescueWindows()
            syncMediaKeys()
        }
        restartCaptureIfStalled()
        if pollCount % 10 == 0, settings.content == .desktop, !isCaptureComplete {
            Task { await resumeCapture() }
        }
    }
}
