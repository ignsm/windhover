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
        settings.magnifierOn = false
        settings.zoom = min(max((fit * 100).rounded(.down) / 100, Settings.zoomRange.lowerBound),
                            Settings.zoomRange.upperBound)
    }

    func setUpVoice() {
        voice.onCommand = { [weak self] command in
            MainActor.assumeIsolated { self?.perform(command) }
        }
        voice.onHeard = { [weak self] words in
            MainActor.assumeIsolated { self?.voiceHeard = String(words.suffix(60)) }
        }
        voice.onProblem = { [weak self] problem in
            MainActor.assumeIsolated { self?.voiceProblem = problem?.localizedDescription }
        }
        syncVoice()
    }

    func syncVoice() {
        voiceProblem = nil
        if settings.voiceEnabled, !settings.voiceHoldToTalk {
            voice.start(language: settings.voiceLanguage)
        } else {
            voice.stop()
        }
    }

    /// Talk shortcut pressed: listen until it is let go. No wake word is needed.
    func beginTalk() {
        guard settings.voiceEnabled, settings.voiceHoldToTalk, !voice.isListening else { return }
        voiceHeard = ""
        voice.start(language: settings.voiceLanguage, needsWakeWord: false)
        presenter?.flash("Listening…")
    }

    /// Talk shortcut let go: the last word gets a moment to be recognised, then the microphone closes.
    func endTalk() {
        guard settings.voiceHoldToTalk else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            if settings.voiceHoldToTalk { voice.stop() }
        }
    }

    func perform(_ command: VoiceCommand) {
        switch command {
        case .recentre: recentre()
        case .zoomIn: zoom(by: 2)
        case .zoomOut: zoom(by: -2)
        case .toggleStabilization: settings.stabilizationEnabled.toggle()
        case .stop: if phase != .idle { stop() }
        case .start: if phase == .idle { Task { await start() } }
        }
        let shown: [VoiceCommand: HotKeyAction] = [.recentre: .recentre, .zoomIn: .zoomIn, .zoomOut: .zoomOut,
                                                   .toggleStabilization: .toggleStabilization]
        if let action = shown[command] { presenter?.flash(confirmation(for: action)) }
    }
}
