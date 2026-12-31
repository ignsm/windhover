import Foundation

extension AppModel {
    func glassesChanged(_ product: Int?) {
        glassesProductID = product
        if product == nil, phase == .showing || phase == .starting {
            teardownOutput()
            setPhase(.waitingForGlasses)
        } else if product != nil, phase == .waitingForGlasses {
            Task { await resumeAfterReconnect() }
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
        if settings.showsRoom != old.showsRoom { syncCamera() }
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
