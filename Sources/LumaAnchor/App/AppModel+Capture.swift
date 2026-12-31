import AppKit
import Metal

extension AppModel {
    func applyCapture() async throws {
        guard let capture else { return }
        guard settings.content == .desktop else {
            await capture.stop()
            return
        }
        guard let glasses = GlassesDisplay.find(), let source = GlassesDisplay.sourceDisplay(excluding: glasses) else {
            throw DisplayError.sourceDisplayMissing
        }
        let native: Bool
        switch settings.captureScale {
        // At 100% one point maps to one glasses pixel; any other zoom resamples,
        // and resampling from native pixels keeps more detail.
        case .auto: native = abs(settings.effectiveZoom - 1) > 0.02
        case .points: native = false
        case .native: native = true
        }
        let options = ScreenCapture.Options(displayID: source, nativeScale: native, showCursor: settings.showCursor,
                                            framesPerSecond: 120)
        guard capture.options != options else { return }
        try await capture.apply(options)
    }

    func syncCapture() async {
        do {
            try await applyCapture()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// macOS can end a screen capture by itself, after a display change or from its own
    /// sharing menu. The picture would freeze on the last frame, so capturing starts again.
    func resumeCapture() async {
        guard !isResumingCapture else { return }
        isResumingCapture = true
        defer { isResumingCapture = false }
        for attempt in 0..<10 {
            guard isShowing, settings.content == .desktop else { return }
            do {
                try await applyCapture()
                lastError = nil
                return
            } catch {
                if attempt == 9 { lastError = error.localizedDescription }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
