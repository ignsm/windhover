import CoreGraphics
import Foundation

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
        let plan = settings.capturePlan
        let options = ScreenCapture.Options(displayID: source, nativeScale: plan.nativeScale,
                                            showCursor: plan.showCursor, framesPerSecond: 120)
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

    func resumeCapture() async {
        guard !isResumingCapture else { return }
        isResumingCapture = true
        defer { isResumingCapture = false }
        let attempts = 10
        for attempt in 1...attempts {
            guard isShowing, settings.content == .desktop else { return }
            do {
                try await applyCapture()
                lastError = nil
                return
            } catch {
                if attempt == attempts { lastError = error.localizedDescription }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
