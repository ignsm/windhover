import CoreGraphics
import Foundation
import QuartzCore

extension AppModel {
    func applyCapture() async throws {
        guard let capture else { return }
        guard settings.content == .desktop else {
            for capture in [capture] + extraCaptures { await capture.stop() }
            return
        }
        guard let glasses = GlassesDisplay.find(),
              let source = virtualDisplays.mainID ?? GlassesDisplay.sourceDisplay(excluding: glasses) else {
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

    func restartCaptureIfStalled() {
        guard settings.content == .desktop, settings.capturePlan.showCursor, !isResumingCapture,
              let pointer = CGEvent(source: nil)?.location,
              let watched = ([capture].compactMap { $0 } + extraCaptures).first(where: { capture in
                  capture.isRunning && capture.options.map { CGDisplayBounds($0.displayID).contains(pointer) } == true
              }), let display = watched.options?.displayID else {
            pointerWatch.forgetMovement()
            return
        }
        let now = CACurrentMediaTime()
        guard let movingSince = pointerWatch.movingSince(pointer: pointer, on: display, now: now),
              pointerWatch.isStalled(lastFrame: watched.lastFrameTime, movingSince: movingSince, now: now) else {
            return
        }
        pointerWatch.restarted(at: now)
        Task { try? await watched.restart() }
    }

    var isCaptureComplete: Bool {
        guard let capture else { return true }
        return capture.isRunning && extraCaptures.prefix(virtualDisplays.ids.count).allSatisfy(\.isRunning)
    }
}
