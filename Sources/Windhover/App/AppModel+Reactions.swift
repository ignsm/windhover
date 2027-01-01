import Foundation

extension AppModel {
    func glassesChanged(_ product: Int?) {
        glassesProductID = product
        if product == nil, phase == .showing || phase == .starting {
            teardownOutput()
            setPhase(.waitingForGlasses)
        } else if product != nil, phase == .waitingForGlasses {
            Task { await resumeAfterReconnect() }
        } else if product != nil, phase == .idle, settings.startsWhenConnected {
            Task { await startWhenTheGlassesDisplayAppears() }
        }
    }

    private func startWhenTheGlassesDisplayAppears() async {
        for _ in 0..<30 {
            guard phase == .idle, glassesConnected, settings.startsWhenConnected else { return }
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
        if settings.screenSlots != old.screenSlots {
            Task {
                stop()
                await start()
            }
            return
        }
        if settings.trackingMode != old.trackingMode { reopenTracker() }
        if settings.capturePlan != old.capturePlan { Task { await syncCapture() } }
        if settings.usesCamera != old.usesCamera || settings.usesHands != old.usesHands { syncCamera() }
    }

    func applySettingsChangedWhileStarting() async {
        if settings.screenSlots != arrangedSlots {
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
