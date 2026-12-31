import Foundation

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
