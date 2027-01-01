import Foundation

extension AppModel {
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
}
