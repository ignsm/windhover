import AppKit

enum CalibrationState: Equatable {
    case idle
    case measuring(progress: Double)
    case done(StillnessMeasurement)
    case failed
}

/// Auto-fit helpers and voice control.
extension AppModel {
    var canCalibrate: Bool {
        if case .measuring = calibration { return false }
        return isShowing && settings.trackingMode != .off && tracker.isOpen
    }

    /// Measures the wearer's natural tremor for a few seconds and fits the
    /// rest thresholds and the lock to it. The result goes into the Custom preset.
    func calibrateStabilization() {
        guard canCalibrate else { return }
        calibration = .measuring(progress: 0)
        let tracker = tracker
        DispatchQueue.global(qos: .userInitiated).async {
            let measurement = Calibrator.measure(tracker: tracker) { progress in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if case .measuring = self.calibration { self.calibration = .measuring(progress: progress) }
                    }
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finishCalibration(measurement) }
            }
        }
    }

    private func finishCalibration(_ measurement: StillnessMeasurement?) {
        guard let measurement else {
            calibration = .failed
            return
        }
        var updated = settings
        updated.customStabilization = Calibrator.parameters(for: measurement)
        updated.preset = .custom
        updated.stabilizationEnabled = true
        settings = updated
        calibration = .done(measurement)
    }

    /// Largest zoom at which the whole captured desktop is inside the glasses' view.
    func fitZoomToView() {
        guard let capture, capture.options != nil, let glasses = GlassesDisplay.find() else { return }
        let display = SIMD2(Double(CGDisplayPixelsWide(glasses)), Double(CGDisplayPixelsHigh(glasses)))
        let fit = min(display.x / capture.pointSize.x, display.y / capture.pointSize.y)
        // Round away from the viewer so the whole desktop stays inside the view.
        let metres = (Settings.referenceDistance / fit / Settings.distanceStep).rounded(.up) * Settings.distanceStep
        settings.distanceMetres = metres
    }

    func setUpVoice() {
        voice.onCommand = { [weak self] command in
            MainActor.assumeIsolated { self?.perform(command) }
        }
        voice.onProblem = { [weak self] problem in
            MainActor.assumeIsolated { self?.voiceProblem = problem?.localizedDescription }
        }
        syncVoice()
    }

    func syncVoice() {
        voiceProblem = nil
        if settings.voiceEnabled {
            voice.start(language: settings.voiceLanguage)
        } else {
            voice.stop()
        }
    }

    func perform(_ command: VoiceCommand) {
        switch command {
        case .recentre: recentre()
        case .zoomIn: zoom(by: 3)
        case .zoomOut: zoom(by: -3)
        case .toggleStabilization: settings.stabilizationEnabled.toggle()
        case .stop: if phase != .idle { stop() }
        case .start: if phase == .idle { Task { await start() } }
        }
    }
}
