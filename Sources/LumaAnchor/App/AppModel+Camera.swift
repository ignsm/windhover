import AVFoundation

extension AppModel {
    /// Runs the glasses camera only while it can be seen: showing, with the room view switched on.
    func syncCamera() {
        guard let camera else { return }
        guard isShowing, settings.showSurroundings, let product = glassesProductID else {
            camera.stop()
            cameraProblem = nil
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            Task { @MainActor in
                guard self.isShowing, self.settings.showSurroundings else { return }
                guard granted else {
                    self.cameraProblem = "Camera access is off. Allow LumaAnchor in System Settings → "
                        + "Privacy & Security → Camera."
                    return
                }
                do {
                    try camera.start(glassesProductID: product)
                    self.cameraProblem = nil
                } catch {
                    self.cameraProblem = error.localizedDescription
                }
            }
        }
    }
}
