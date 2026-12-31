import AVFoundation

extension AppModel {
    func syncCamera() {
        guard let camera else { return }
        guard isShowing, settings.showsRoom, let product = glassesProductID else {
            camera.stop()
            cameraProblem = nil
            return
        }
        Task {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard isShowing, settings.showsRoom else { return }
            guard granted else {
                cameraProblem = "Camera access is off. Allow LumaAnchor in System Settings → "
                    + "Privacy & Security → Camera."
                return
            }
            do {
                try camera.start(glassesProductID: product)
                cameraProblem = nil
            } catch {
                cameraProblem = error.localizedDescription
            }
        }
    }
}
