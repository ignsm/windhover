import AppKit

extension AppModel {
    private static let turningHead: Float = 0.35
    private static let scrollPixelsPerFrameWidth = 2600.0

    func syncHands() {
        guard let camera, let presenter else { return }
        if handTracker == nil {
            let tracker = HandTracker()
            tracker.onLook = { [weak self, weak presenter] look in
                presenter?.handMask?.draw(hands: look.hands, heightShare: look.heightShare, person: look.person,
                                          picture: look.picture)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.handsChanged(look.hands, at: look.time) }
                }
            }
            camera.onPicture = { [weak tracker] in tracker?.process($0, frame: $1) }
            handTracker = tracker
        }
        let wanted = isShowing && settings.usesHands
        handTracker?.set(isOn: wanted, cutsOut: settings.showHands)
        if !wanted || !settings.handGestures { endHandGesture() }
        guard !wanted else { return }
        handTracker?.afterPendingLooks { [weak presenter] in presenter?.handMask?.clear() }
        handsInView = nil
    }

    func pollHands() {
        let seen = handTracker?.isOn == true ? handTracker?.handsInView : nil
        if seen != handsInView { handsInView = seen }
    }

    private func endHandGesture() {
        hands.hidesLevel?.cancel()
        hands.log.close()
        let preview = hands.zoomPreview
        hands = HandSession()
        presenter?.levelBar?.show(nil)
        if preview != nil { pushConfig() }
    }

    private func handsChanged(_ seen: [Hand], at time: Double) {
        if isRecording != hands.log.isOpen { isRecording ? hands.log.open() : hands.log.close() }
        let headSpeed = tracker.isOpen ? tracker.imuState().angularSpeed : 0
        let isLive = isShowing && settings.handGestures && handTracker?.isOn == true
        let turning = headSpeed > Self.turningHead
        let events = isLive ? hands.gestures.update(hands: seen, time: time, headIsTurning: turning) : []
        hands.log.note(time: time, headSpeed: headSpeed, hands: seen, events: events,
                       state: "live \(isLive) fixed \(settings.fixedInRoom) tracker \(tracker.isOpen) screens \(settings.screenCount)")
        for event in events {
            switch event {
            case .levelBegan(let kind): beginLevel(kind)
            case .levelStep(let kind, let steps): adjust(kind, by: steps)
            case .levelEnded: endLevel()
            case .resizeBegan: hands.zoomAtGrab = settings.magnifierOn ? nil : settings.zoom
            case .resize(let scale): resize(by: scale)
            case .resizeEnded: endResize()
            case .swipe(let direction): lookAtNeighbour(direction)
            case .scrollBegan: hands.scrollRemainder = .zero
            case .scroll(let travel): scroll(by: travel)
            case .scrollEnded: break
            }
        }
    }

    private func beginLevel(_ kind: GlassesLevel) {
        hands.hidesLevel?.cancel()
        hands.pendingSteps = 0
        guard tracker.isOpen else {
            presenter?.flash("Brightness and volume gestures need the screen fixed in the room")
            return
        }
        hands.heldLevel = kind
        adjust(kind, by: 0)
    }

    private func adjust(_ kind: GlassesLevel, by steps: Int) {
        guard hands.heldLevel == kind, tracker.isOpen else { return }
        hands.pendingSteps += steps
        guard !isAdjustingLevel else { return }
        let change = hands.pendingSteps
        hands.pendingSteps = 0
        isAdjustingLevel = true
        let tracker = tracker
        trackerQueue.async {
            let result = tracker.adjust(kind) { current, _ in current + change }
            Task { @MainActor in
                self.isAdjustingLevel = false
                guard self.hands.heldLevel == kind else { return }
                if let result {
                    let level = LevelBar.Level(kind: kind, value: result.value, maximum: result.maximum)
                    if level != self.hands.shownLevel {
                        self.hands.shownLevel = level
                        self.presenter?.levelBar?.show(level)
                    }
                }
                if self.hands.pendingSteps != 0 { self.adjust(kind, by: 0) }
            }
        }
    }

    private func endLevel() {
        hands.heldLevel = nil
        hands.pendingSteps = 0
        hands.hidesLevel?.cancel()
        hands.hidesLevel = Task {
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled, hands.heldLevel == nil else { return }
            hands.shownLevel = nil
            presenter?.levelBar?.show(nil)
        }
    }

    private func resize(by scale: Double) {
        guard let start = hands.zoomAtGrab, scale.isFinite else { return }
        let range = Settings.zoomRange
        let zoom = min(max((start * scale * 100).rounded() / 100, range.lowerBound), range.upperBound)
        guard zoom != hands.zoomPreview else { return }
        hands.zoomPreview = zoom
        pushConfig()
        presenter?.flash("Size \(Int((zoom * 100).rounded()))%")
    }

    private func endResize() {
        let chosen = hands.zoomPreview
        hands.zoomAtGrab = nil
        hands.zoomPreview = nil
        if let chosen, chosen != settings.zoom { settings.zoom = chosen } else { pushConfig() }
    }

    private func scroll(by travel: SIMD2<Double>) {
        guard WindowRescue.isAllowed else {
            presenter?.flash("Scrolling by hand needs Accessibility access")
            return
        }
        let wanted = hands.scrollRemainder + travel * Self.scrollPixelsPerFrameWidth
        let whole = SIMD2(wanted.x.rounded(.towardZero), wanted.y.rounded(.towardZero))
        hands.scrollRemainder = wanted - whole
        guard whole != .zero else { return }
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(whole.y),
                wheel2: Int32(whole.x), wheel3: 0)?.post(tap: .cghidEventTap)
    }

    private func lookAtNeighbour(_ direction: Int) {
        let slots = settings.screenSlots
        guard settings.fixedInRoom, tracker.isOpen, slots.count > 1, let first = slots.min(), let last = slots.max() else {
            return
        }
        let wanted = min(max(focusSlot - direction, first), last)
        guard wanted != focusSlot else { return }
        focusSlot = wanted
        pushConfig()
        presenter?.flash("Screen \(wanted - first + 1) of \(slots.count)")
    }
}
