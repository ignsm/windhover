import Foundation

extension AppModel {
    func setUpVoice() {
        voice.onCommand = { [weak self] command in
            MainActor.assumeIsolated { self?.perform(command, zoomSteps: 2) }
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
            voice.start(language: settings.voiceLanguage, wakeWord: settings.voiceWakeWord)
        } else {
            voice.stop()
        }
    }

    func beginTalk() {
        guard settings.voiceEnabled, settings.voiceHoldToTalk else { return }
        let wasClosing = talkEnd != nil
        talkEnd?.cancel()
        talkEnd = nil
        guard !wasClosing || !voice.isListening else { return }
        voiceHeard = ""
        voice.start(language: settings.voiceLanguage, wakeWord: settings.voiceWakeWord, needsWakeWord: false)
        presenter?.flash("Listening…")
    }

    func endTalk() {
        guard settings.voiceHoldToTalk else { return }
        talkEnd = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            talkEnd = nil
            if settings.voiceHoldToTalk { voice.stop() }
        }
    }
}
