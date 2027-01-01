import Foundation
import simd

extension AppModel {
    func openTracker() async throws {
        let mode = settings.trackingMode
        guard mode != .off, let product = glassesProductID else {
            closeTracker()
            return
        }
        let tracker = tracker
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            trackerQueue.async {
                continuation.resume(with: Result { try tracker.open(productID: product, sixDoF: mode == .sixDoF) })
            }
        }
        openedTrackingMode = mode
    }

    func closeTracker() {
        openedTrackingMode = nil
        let tracker = tracker
        trackerQueue.async { tracker.close() }
    }

    func reopenTracker() {
        let mine = session
        Task {
            guard mine == session else { return }
            do {
                try await openTracker()
                guard mine == session else { return }
                recentreWhenSettled(session: mine)
            } catch {
                if mine == session { lastError = error.localizedDescription }
            }
        }
    }

    func waitForTrackerToSettle(session mine: Int) async {
        guard settings.trackingMode != .off, tracker.isOpen else { return }
        var previous = tracker.sample(prediction: 0)?.pose.orientation
        var calmChecks = 0
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(100))
            guard mine == session else { return }
            guard let current = tracker.sample(prediction: 0)?.pose.orientation else {
                calmChecks = 0
                continue
            }
            let drift = degrees(previous?.angle(to: current) ?? .pi)
            let headMotion = degrees(Double(tracker.imuState().angularSpeed)) * 0.1
            calmChecks = drift < headMotion + 0.05 ? calmChecks + 1 : 0
            previous = current
            if calmChecks >= 4 { return }
        }
    }

    func recentreOnceTheGlassesAreOn(session mine: Int) {
        Task {
            var centred = tracker.sample(prediction: 0)?.pose
            var calmChecks = 0
            for check in 0..<Self.checksAfterStart {
                try? await Task.sleep(for: .milliseconds(100))
                guard mine == session, isShowing else { return }
                guard tracker.isOpen, let now = tracker.sample(prediction: 0)?.pose else { continue }
                calmChecks = tracker.imuState().angularSpeed < Self.calmHead ? calmChecks + 1 : 0
                guard let from = centred else {
                    centred = now
                    continue
                }
                let turned = degrees(from.orientation.angle(to: now.orientation))
                let moved = simd_distance(from.position, now.position)
                let isSettling = check < Self.settlingChecks && calmChecks >= 3
                    && (turned > Self.settlingTurn || moved > Self.settlingMove)
                guard isSettling || (calmChecks >= 8 && turned > Self.lookedAway) else { continue }
                recentre()
                centred = now
                calmChecks = 0
            }
        }
    }

    private static let checksAfterStart = 80
    private static let settlingChecks = 40
    private static let settlingTurn = 2.0
    private static let settlingMove = 0.03
    private static let calmHead: Float = 0.12
    private static let lookedAway = 20.0

    private func recentreWhenSettled(session mine: Int) {
        recentre()
        Task {
            for delay in [0.5, 1.0] {
                try? await Task.sleep(for: .seconds(delay))
                guard mine == session, isShowing else { return }
                recentre()
            }
        }
    }
}
