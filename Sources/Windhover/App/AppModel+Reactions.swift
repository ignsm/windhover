import Foundation

extension AppModel {
    func glassesChanged(_ product: Int?) {
        let wasConnected = glassesConnected
        glassesProductID = product
        if product == nil { glassesLeftAt = Date() }
        if product == nil, phase == .showing || phase == .starting {
            teardownOutput()
            setPhase(.waitingForGlasses)
        } else if product != nil, phase == .waitingForGlasses {
            Task { await resumeAfterReconnect() }
        } else if product != nil, !wasConnected, phase == .idle, settings.startsWhenConnected {
            let away = glassesLeftAt.map { Date().timeIntervalSince($0) } ?? .infinity
            guard !stoppedByOwner || away >= Self.reconnectPause else { return }
            stoppedByOwner = false
            autoStart?.cancel()
            autoStart = Task { await startWhenTheGlassesDisplayAppears() }
        }
    }

    private static let reconnectPause = 3.0

    private func startWhenTheGlassesDisplayAppears() async {
        for _ in 0..<30 {
            guard !Task.isCancelled, phase == .idle, glassesConnected, settings.startsWhenConnected else { return }
            if GlassesDisplay.find() != nil {
                await start()
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    func settingsChanged(from old: Settings) {
        pushConfig()
        if settings.shortcuts != old.shortcuts { registerHotKeys() }
        if settings.glassesKeys != old.glassesKeys { syncMediaKeys() }
        if settings.voiceEnabled != old.voiceEnabled || settings.voiceLanguage != old.voiceLanguage
            || settings.voiceHoldToTalk != old.voiceHoldToTalk
            || settings.voiceWakeWord != old.voiceWakeWord { syncVoice() }
        guard phase == .showing else { return }
        if settings.displayPlan != old.displayPlan {
            Task {
                stop()
                await start()
            }
            return
        }
        if settings.trackingMode != old.trackingMode { reopenTracker() }
        if settings.isSeparate, settings.separateResolution != old.separateResolution { Task { await resizeSeparateScreens() } }
        if settings.capturePlan != old.capturePlan { Task { await syncCapture() } }
        if settings.usesCamera != old.usesCamera || settings.showHands != old.showHands
            || settings.handGestures != old.handGestures { syncCamera() }
    }

    func applySettingsChangedWhileStarting() async {
        if settings.displayPlan != arrangedPlan {
            Task {
                stop()
                await start()
            }
            return
        }
        if openedTrackingMode != settings.trackingMode { reopenTracker() }
        await syncCapture()
        syncCamera()
    }
}
