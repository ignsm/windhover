import AppKit

extension AppModel {
    private static let doubleClickSeconds = 0.5
    private static let dragSlack = 14.0
    private static let bounceSeconds = 0.25
    private static let doubleClickDistance = 40.0

    func act(on event: HandGestures.Event, at time: Double) {
        switch event {
        case .tap(let place): click(at: place, time: time)
        case .scrollBegan(let place):
            hands.scrollRemainder = .zero
            if canSendInput("Scrolling"), let point = desktopPoint(place) { mouse(.mouseMoved, at: point) }
        case .scroll(let from, let place): scroll(from: from, to: place)
        case .scrollEnded: break
        case .dragBegan(let place): beginDrag(at: place)
        case .drag(let place): drag(to: place)
        case .dragEnded: endDrag()
        case .zoomBegan(let place): beginZoom(at: place)
        case .zoom(let scale): zoom(to: scale)
        case .zoomEnded: endZoom()
        case .swipe(let direction): wave(direction)
        }
    }

    func endDrag() {
        guard let point = hands.dragPoint else { return }
        hands.dragPoint = nil
        mouse(.leftMouseUp, at: hands.dragStart ?? point)
        hands.dragStart = nil
    }

    private func desktopPoint(_ place: SIMD2<Double>) -> CGPoint? {
        presenter?.pointerMap.desktopPoint(camera: cameraPlace(place), heightShare: hands.heightShare)
    }

    private func click(at place: SIMD2<Double>, time: Double) {
        guard canSendInput("Clicking"), var point = desktopPoint(place) else { return }
        if let last = hands.lastClick, time - last.time < Self.bounceSeconds { return }
        var clicks: Int64 = 1
        if let last = hands.lastClick, time - last.time < Self.doubleClickSeconds,
           hypot(last.point.x - point.x, last.point.y - point.y) < Self.doubleClickDistance {
            point = last.point
            clicks = 2
        }
        hands.lastClick = (clicks == 1 ? time : time - Self.doubleClickSeconds, point)
        mouse(.mouseMoved, at: point)
        mouse(.leftMouseDown, at: point, clicks: clicks)
        mouse(.leftMouseUp, at: point, clicks: clicks)
    }

    private func beginDrag(at place: SIMD2<Double>) {
        guard canSendInput("Dragging"), let point = desktopPoint(place) else { return }
        hands.dragPoint = point
        hands.dragStart = point
        mouse(.mouseMoved, at: point)
        mouse(.leftMouseDown, at: point)
    }

    private func drag(to place: SIMD2<Double>) {
        guard hands.dragPoint != nil, let point = desktopPoint(place) else { return }
        if let start = hands.dragStart {
            guard hypot(point.x - start.x, point.y - start.y) > Self.dragSlack else { return }
            hands.dragStart = nil
        }
        hands.dragPoint = point
        mouse(.leftMouseDragged, at: point)
    }

    private func scroll(from: SIMD2<Double>, to place: SIMD2<Double>) {
        guard WindowRescue.isAllowed, let start = desktopPoint(from), let end = desktopPoint(place) else { return }
        let wanted = hands.scrollRemainder + SIMD2(end.x - start.x, end.y - start.y)
        let whole = SIMD2(wanted.x.rounded(.towardZero), wanted.y.rounded(.towardZero))
        hands.scrollRemainder = wanted - whole
        guard whole != .zero else { return }
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(whole.y),
                wheel2: Int32(whole.x), wheel3: 0)?.post(tap: .cghidEventTap)
    }

    private func wave(_ direction: Int) {
        let slots = settings.screenSlots
        if settings.fixedInRoom, tracker.isOpen, slots.count > 1, let first = slots.min(), let last = slots.max() {
            let wanted = min(max(focusSlot - direction, first), last)
            guard wanted != focusSlot else { return }
            focusSlot = wanted
            pushConfig()
            presenter?.flash("Screen \(wanted - first + 1) of \(slots.count)")
            return
        }
        guard canSendInput("Switching spaces") else { return }
        presenter?.flash(direction < 0 ? "Next space" : "Previous space")
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: direction < 0 ? 124 : 123, keyDown: isDown)
            event?.flags = [.maskControl, .maskSecondaryFn, .maskNumericPad]
            event?.post(tap: .cghidEventTap)
        }
    }

    private func canSendInput(_ what: String) -> Bool {
        if WindowRescue.isAllowed { return true }
        presenter?.flash("\(what) by hand needs Accessibility access")
        return false
    }

    private func mouse(_ type: CGEventType, at point: CGPoint, clicks: Int64 = 1) {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
        event?.setIntegerValueField(.mouseEventClickState, value: clicks)
        event?.post(tap: .cghidEventTap)
    }
}
