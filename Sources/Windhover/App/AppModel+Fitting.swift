import AppKit

enum CalibrationState: Equatable {
    case idle
    case measuring(progress: Double)
    case done(StillnessMeasurement)
    case failed
}

extension AppModel {
    var canCalibrate: Bool {
        if case .measuring = calibration { return false }
        return isShowing && settings.trackingMode != .off && tracker.isOpen
    }

    func calibrateStabilization() {
        guard canCalibrate else { return }
        calibration = .measuring(progress: 0)
        let tracker = tracker
        DispatchQueue.global(qos: .userInitiated).async {
            let measurement = Calibrator.measure(tracker: tracker) { progress in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if case .measuring = self.calibration { self.calibration = .measuring(progress: progress) }
                    }
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finishCalibration(measurement) }
            }
        }
    }

    private func finishCalibration(_ measurement: StillnessMeasurement?) {
        guard let measurement else {
            calibration = .failed
            return
        }
        var updated = settings
        updated.customStabilization = Calibrator.parameters(for: measurement)
        updated.preset = .custom
        updated.stabilizationEnabled = true
        settings = updated
        calibration = .done(measurement)
    }

    func fitZoomToView() {
        guard let capture, capture.options != nil, let glasses = GlassesDisplay.find() else { return }
        let display = SIMD2(Double(CGDisplayPixelsWide(glasses)), Double(CGDisplayPixelsHigh(glasses)))
        let fit = min(display.x / capture.pointSize.x, display.y / capture.pointSize.y)
        settings.magnifierOn = false
        settings.zoom = min(max((fit * 100).rounded(.down) / 100, Settings.zoomRange.lowerBound),
                            Settings.zoomRange.upperBound)
    }
}
