import AppKit

extension AppModel {
    private static let turningHead: Float = 0.35
    private static let aimGap = 1.6

    func syncHands() {
        guard let camera, let presenter else { return }
        if handTracker == nil {
            let tracker = HandTracker()
            tracker.onLook = { [weak self, weak presenter] look in
                presenter?.handMask?.draw(hands: look.hands, heightShare: look.heightShare, person: look.person,
                                          picture: look.picture, time: look.time)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.handsChanged(look) }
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
        hands.log.close()
        handTracker?.dump.close()
        endDrag()
        let preview = hands.zoomPreview ?? hands.tiltPreview
        hands = HandSession()
        presenter?.aimMark?.show(nil)
        if preview != nil { pushConfig() }
    }

    private func handsChanged(_ look: HandTracker.Look) {
        if isRecording != hands.log.isOpen {
            isRecording ? hands.log.open() : hands.log.close()
            if isRecording, let log = hands.log.url {
                handTracker?.dump.open(at: log.deletingPathExtension().appendingPathExtension("camera.mov"))
            } else {
                handTracker?.dump.close()
            }
        }
        hands.heightShare = look.heightShare
        let headSpeed = tracker.isOpen ? tracker.imuState().angularSpeed : 0
        let isLive = isShowing && settings.handGestures && handTracker?.isOn == true
        let events = isLive ? hands.gestures.update(hands: look.hands, blobs: look.blobs, time: look.time,
                                                    headIsTurning: headSpeed > Self.turningHead) : []
        hands.log.note(time: look.time, headSpeed: headSpeed, hands: look.hands, blobs: look.blobs, events: events,
                       state: "live \(isLive) stage \(hands.gestures.stage)")
        for event in events { act(on: event, at: look.time) }
        let aiming = look.hands.filter { $0.size >= HandGestures.smallestHand && $0.pinchGap < Self.aimGap }
        let aim = isLive && aiming.count == 1 ? aiming.first : nil
        presenter?.aimMark?.show(aim.map {
            AimMark.Aim(place: cameraPlace($0.pinchPoint), heightShare: look.heightShare, stage: hands.gestures.stage)
        })
    }

    func cameraPlace(_ point: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2(point.x, point.y / max(hands.heightShare, 1e-6))
    }
}
