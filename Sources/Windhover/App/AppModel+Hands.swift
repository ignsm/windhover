import Foundation

extension AppModel {
    func syncHands() {
        guard let camera, let presenter else { return }
        if handTracker == nil {
            let tracker = HandTracker()
            tracker.onHands = { [weak self, weak presenter] hands, heightShare, time in
                presenter?.handsLayer?.draw(hands: hands, heightShare: heightShare)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.handsChanged(hands, at: time) }
                }
            }
            camera.onPicture = { [weak tracker] in tracker?.process($0) }
            handTracker = tracker
        }
        let wanted = isShowing && settings.usesHands
        handTracker?.isOn = wanted
        guard !wanted else { return }
        presenter.handsLayer?.draw(hands: [], heightShare: 1)
        presenter.handsLayer?.show(nil)
        hands = HandSession()
        handsInView = nil
    }

    func pollHands() {
        let seen = handTracker?.isOn == true ? handTracker?.handsInView : nil
        if seen != handsInView { handsInView = seen }
    }

    private func handsChanged(_ seen: [Hand], at time: Double) {
        guard isShowing, settings.handGestures else { return }
        for event in hands.gestures.update(hands: seen, time: time) {
            switch event {
            case .levelBegan(let kind): adjust(kind, by: 0)
            case .levelStep(let kind, let steps): adjust(kind, by: steps)
            case .levelEnded: hideLevelSoon()
            case .resizeBegan: hands.zoomAtGrab = settings.magnifierOn ? nil : settings.zoom
            case .resize(let scale): resize(by: scale)
            case .resizeEnded: hands.zoomAtGrab = nil
            case .swipe(let direction): lookAtNeighbour(direction)
            }
        }
    }

    private func adjust(_ kind: GlassesLevel, by steps: Int) {
        hands.hidesLevel?.cancel()
        hands.pendingSteps += steps
        guard !isAdjustingLevel else { return }
        guard tracker.isOpen else {
            presenter?.flash("Gestures for sound and brightness need the screen fixed in the room")
            return
        }
        let change = hands.pendingSteps
        hands.pendingSteps = 0
        isAdjustingLevel = true
        let tracker = tracker
        trackerQueue.async {
            let result = tracker.adjust(kind) { current, _ in current + change }
            Task { @MainActor in
                self.isAdjustingLevel = false
                if let result {
                    let level = HandsLayer.Level(kind: kind, value: result.value, maximum: result.maximum)
                    if level != self.hands.level {
                        self.hands.level = level
                        self.presenter?.handsLayer?.show(level)
                    }
                }
                if self.hands.pendingSteps != 0 { self.adjust(kind, by: 0) }
            }
        }
    }

    private func hideLevelSoon() {
        hands.hidesLevel?.cancel()
        hands.hidesLevel = Task {
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            hands.level = nil
            presenter?.handsLayer?.show(nil)
        }
    }

    private func resize(by scale: Double) {
        guard let start = hands.zoomAtGrab, scale.isFinite else { return }
        let range = Settings.zoomRange
        let zoom = min(max((start * scale * 100).rounded() / 100, range.lowerBound), range.upperBound)
        guard zoom != settings.zoom else { return }
        settings.zoom = zoom
        if let message = confirmation(for: .zoomIn) { presenter?.flash(message) }
    }

    private func lookAtNeighbour(_ direction: Int) {
        let slots = settings.screenSlots
        guard slots.count > 1, let first = slots.min(), let last = slots.max() else { return }
        let wanted = min(max(focusSlot - direction, first), last)
        guard wanted != focusSlot else { return }
        focusSlot = wanted
        pushConfig()
        presenter?.flash("Screen \(wanted - first + 1) of \(slots.count)")
    }
}
