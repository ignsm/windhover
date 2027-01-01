import AppKit

extension AppModel {
    private static let turningHead: Float = 0.35

    func syncHands() {
        guard let camera, let presenter else { return }
        if handTracker == nil {
            let tracker = HandTracker()
            tracker.onLook = { [weak self, weak presenter] look in
                presenter?.handMask?.draw(hands: look.hands, heightShare: look.heightShare, person: look.person,
                                          picture: look.picture, time: look.time)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.handsChanged(look.hands, blobs: look.blobs, at: look.time) }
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
        guard isShowing, let stall = handTracker?.stall else { return }
        NSLog("Windhover: hand tracking stalled (%@), restarting it", stall.rawValue)
        handTracker?.recover()
        guard stall == .camera else { return }
        camera?.stop()
        syncCamera()
    }

    private func endHandGesture() {
        hands.hidesLevel?.cancel()
        hands.log.close()
        let preview = hands.zoomPreview ?? hands.tiltPreview
        hands = HandSession()
        presenter?.levelBar?.show(nil)
        if preview != nil { pushConfig() }
    }

    private func handsChanged(_ seen: [Hand], blobs: [SIMD2<Double>], at time: Double) {
        if isRecording != hands.log.isOpen { isRecording ? hands.log.open() : hands.log.close() }
        let headSpeed = tracker.isOpen ? tracker.imuState().angularSpeed : 0
        let isLive = isShowing && settings.handGestures && handTracker?.isOn == true
        let turning = headSpeed > Self.turningHead
        let events = isLive ? hands.gestures.update(hands: seen, blobs: blobs, time: time, headIsTurning: turning) : []
        hands.log.note(time: time, headSpeed: headSpeed, hands: seen, blobs: blobs, events: events,
                       state: "live \(isLive) fixed \(settings.fixedInRoom) tracker \(tracker.isOpen) screens \(settings.screenCount)")
        for event in events {
            switch event {
            case .levelBegan(let kind): beginLevel(kind)
            case .levelStep(let kind, let steps): adjust(kind, by: steps)
            case .levelEnded: endLevel()
            case .resizeBegan:
                hands.zoomAtGrab = settings.magnifierOn ? nil : settings.zoom
                hands.tiltAtGrab = settings.tiltDegrees
            case .resize(let scale, let turn): resize(by: scale, turn: turn)
            case .resizeEnded: endResize()
            case .swipe(let direction): wave(direction)
            case .pageZoom(let steps): zoomPage(by: steps)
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
}
