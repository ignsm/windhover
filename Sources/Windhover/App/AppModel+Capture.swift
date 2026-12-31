import CoreGraphics
import Foundation

extension AppModel {
    func applyCapture() async throws {
        guard let capture else { return }
        guard settings.content == .desktop else {
            for capture in [capture] + extraCaptures { await capture.stop() }
            return
        }
        guard let glasses = GlassesDisplay.find(), let source = GlassesDisplay.sourceDisplay(excluding: glasses) else {
            throw DisplayError.sourceDisplayMissing
        }
        let plan = settings.capturePlan
        var options = ScreenCapture.Options(displayID: source, nativeScale: plan.nativeScale,
                                            showCursor: plan.showCursor, framesPerSecond: 120)
        try await capture.apply(options)
        for (index, extra) in extraCaptures.enumerated() {
            guard index < virtualDisplays.ids.count else {
                await extra.stop()
                continue
            }
            options.displayID = virtualDisplays.ids[index]
            try await extra.apply(options)
        }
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

    var isCaptureComplete: Bool {
        guard let capture else { return true }
        return capture.isRunning && extraCaptures.prefix(virtualDisplays.ids.count).allSatisfy(\.isRunning)
    }
}
