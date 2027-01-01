import AppKit

extension AppModel {
    private static let scrollPixelsPerFrameWidth = 2600.0
    private static let turnDeadZone = 5.0
    private static let turnShare = 0.6
    private static let turnSmoothing = 0.2

    func resize(by scale: Double, turn: Double) {
        guard scale.isFinite, turn.isFinite else { return }
        if let start = hands.zoomAtGrab {
            let range = Settings.zoomRange
            let zoom = min(max((start * scale * 100).rounded() / 100, range.lowerBound), range.upperBound)
            if zoom != hands.zoomPreview {
                hands.zoomPreview = zoom
                pushConfig()
                presenter?.flash("Size \(Int((zoom * 100).rounded()))%")
            }
        }
        let seen = turn * 180 / .pi
        let degrees = hands.turnSmoothed.map { $0 + (seen - $0) * Self.turnSmoothing } ?? seen
        hands.turnSmoothed = degrees
        let grabbedAt = hands.turnAtGrab ?? degrees
        hands.turnAtGrab = grabbedAt
        if abs(degrees - grabbedAt) > Self.turnDeadZone { hands.isTurning = true }
        guard hands.isTurning else { return }
        let past = max(abs(degrees) - Self.turnDeadZone, 0) * (degrees < 0 ? -1 : 1)
        let range = Settings.tiltRange
        let tilt = min(max((past * Self.turnShare * 10).rounded() / 10, range.lowerBound), range.upperBound)
        guard hands.tiltAtGrab != nil, tilt != hands.tiltPreview ?? settings.tiltDegrees else { return }
        hands.tiltPreview = tilt
        pushConfig()
        presenter?.flash("Tilt \(tilt.formatted(.number.precision(.fractionLength(0...1))))°")
    }

    func endResize() {
        var chosen = settings
        if let zoom = hands.zoomPreview { chosen.zoom = zoom }
        if let tilt = hands.tiltPreview { chosen.tiltDegrees = tilt }
        hands.zoomAtGrab = nil
        hands.zoomPreview = nil
        hands.tiltAtGrab = nil
        hands.tiltPreview = nil
        hands.turnSmoothed = nil
        hands.turnAtGrab = nil
        hands.isTurning = false
        if chosen.zoom != settings.zoom || chosen.tiltDegrees != settings.tiltDegrees {
            settings = chosen
        } else {
            pushConfig()
        }
    }

    func scroll(by travel: SIMD2<Double>) {
        guard canSendInput("Scrolling") else { return }
        let wanted = hands.scrollRemainder + travel * Self.scrollPixelsPerFrameWidth
        let whole = SIMD2(wanted.x.rounded(.towardZero), wanted.y.rounded(.towardZero))
        hands.scrollRemainder = wanted - whole
        guard whole != .zero else { return }
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(whole.y),
                wheel2: Int32(whole.x), wheel3: 0)?.post(tap: .cghidEventTap)
    }

    func zoomPage(by steps: Int) {
        guard steps != 0, canSendInput("Page zoom") else { return }
        for _ in 0..<min(abs(steps), 3) { press(steps > 0 ? 24 : 27, with: .maskCommand) }
        presenter?.flash(steps > 0 ? "Zoom in" : "Zoom out")
    }

    func wave(_ direction: Int) {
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
        press(direction < 0 ? 124 : 123, with: [.maskControl, .maskSecondaryFn, .maskNumericPad])
    }

    private func canSendInput(_ what: String) -> Bool {
        if WindowRescue.isAllowed { return true }
        presenter?.flash("\(what) by hand needs Accessibility access")
        return false
    }

    private func press(_ key: CGKeyCode, with flags: CGEventFlags) {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }
}
