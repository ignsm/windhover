import Foundation

extension AppModel {
    func takeScreenshot() {
        guard let recorder = activeRecorder else { return }
        recorder.takeStill()
    }

    func toggleRecording() {
        guard let presenter, let recorder = activeRecorder else { return }
        if recorder.isRecording {
            recorder.stopRecording()
            return
        }
        do {
            let size = presenter.pixelSize
            try recorder.startRecording(width: size.width, height: size.height)
            isRecording = true
            presenter.flash("Recording")
        } catch {
            presenter.flash(error.localizedDescription)
        }
    }

    private var activeRecorder: FrameRecorder? {
        guard isShowing, let recorder = presenter?.recorder else { return nil }
        recorder.onResult = { [weak self] in self?.captureFinished($0) }
        return recorder
    }

    private func captureFinished(_ result: Result<FrameRecorder.Saved, Error>) {
        switch result {
        case .success(.still): presenter?.flash("Screenshot saved")
        case .success(.movie):
            isRecording = false
            presenter?.flash("Video saved")
        case .failure(let error):
            isRecording = presenter?.recorder?.isRecording ?? false
            presenter?.flash(error.localizedDescription)
        }
    }
}
