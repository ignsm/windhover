import AppKit

extension AppModel {
    func syncMediaKeys() {
        guard settings.glassesKeys, isShowing, WindowRescue.isAllowed else {
            mediaKeys.remove()
            return
        }
        mediaKeys.onPress = { [weak self] key, isRepeat in
            MainActor.assumeIsolated { self?.pressed(key, isRepeat: isRepeat) ?? false }
        }
        mediaKeys.install()
    }

    private func pressed(_ key: MediaKeys.Key, isRepeat: Bool) -> Bool {
        guard isShowing, tracker.isOpen else { return false }
        let level: GlassesLevel = key == .brightnessUp || key == .brightnessDown ? .brightness : .volume
        if level == .volume, !AudioRoute.playsThroughGlasses { return false }
        guard !isAdjustingLevel, !(key == .mute && isRepeat) else { return true }
        isAdjustingLevel = true
        let tracker = tracker
        let unmuted = volumeBeforeMute
        trackerQueue.async {
            var before = 0
            let result = tracker.adjust(level) { current, maximum in
                before = current
                switch key {
                case .volumeUp, .brightnessUp: return current + 1
                case .volumeDown, .brightnessDown: return current - 1
                case .mute: return current > 0 ? 0 : (unmuted ?? max(maximum / 3, 1))
                }
            }
            Task { @MainActor in
                self.isAdjustingLevel = false
                if key == .mute, before > 0 { self.volumeBeforeMute = before }
                self.announce(level, result)
            }
        }
        return true
    }

    private func announce(_ level: GlassesLevel, _ result: (value: Int, maximum: Int)?) {
        let name = level == .volume ? "Volume" : "Brightness"
        guard let result else {
            presenter?.flash("\(name): the glasses did not answer")
            return
        }
        presenter?.flash(level == .volume && result.value == 0 ? "Muted" : "\(name) \(result.value) of \(result.maximum)")
    }
}
