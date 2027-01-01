import AVFoundation

extension AppModel {
    func takeScreenshot() {
        guard let recorder = activeRecorder else { return }
        recorder.takeStill()
    }

    func toggleRecording() {
        setRecording(recordingStart == nil && !(presenter?.recorder?.isRecording ?? false))
    }

    func setRecording(_ on: Bool) {
        if on, recordingStart != nil { return }
        recordingStart?.cancel()
        recordingStart = nil
        guard let recorder = activeRecorder, recorder.isRecording != on else { return }
        guard on else {
            handTracker?.dump.close()
            return recorder.stopRecording()
        }
        guard settings.recordsVoice else { return startRecording(withSound: false) }
        let mine = session
        recordingStart = Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .audio)
            guard !Task.isCancelled, mine == session else { return }
            recordingStart = nil
            startRecording(withSound: allowed)
        }
    }

    private func startRecording(withSound: Bool) {
        guard let presenter, let recorder = activeRecorder, !recorder.isRecording else { return }
        do {
            let size = presenter.pixelSize
            let hasSound = try recorder.startRecording(width: size.width, height: size.height, withSound: withSound)
            isRecording = true
            presenter.flash(hasSound ? "Recording with microphone" : "Recording without sound")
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
        case .success(.movie): presenter?.flash("Video saved")
        case .failure(let error): presenter?.flash(error.localizedDescription)
        }
        isRecording = presenter?.recorder?.isRecording ?? false
    }
}
