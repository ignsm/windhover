import AppKit

extension AppModel {
    private static let smoothing = 0.5
    private static let smallestStep = 0.004

    func beginZoom(at place: SIMD2<Double>) {
        guard WindowRescue.isAllowed else { return presenter?.flash("Zooming by hand needs Accessibility access") ?? () }
        let point = presenter?.pointerMap.desktopPoint(camera: cameraPlace(place), heightShare: hands.heightShare)
        if let point {
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }
        hands.zoomPoint = point
        hands.zoomScale = 1
        MagnifyEvent.post(0, phase: .began, at: point)
    }

    func zoom(to scale: Double) {
        guard let last = hands.zoomScale, scale.isFinite, scale > 0 else { return }
        let smooth = last + (scale - last) * Self.smoothing
        let step = smooth / last - 1
        guard abs(step) >= Self.smallestStep else { return }
        hands.zoomScale = smooth
        MagnifyEvent.post(step, phase: .changed, at: hands.zoomPoint)
    }

    func endZoom() {
        guard hands.zoomScale != nil else { return }
        hands.zoomScale = nil
        MagnifyEvent.post(0, phase: .ended, at: hands.zoomPoint)
    }
}
