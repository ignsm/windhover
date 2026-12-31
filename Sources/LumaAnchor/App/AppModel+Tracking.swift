import AppKit
import Metal

extension AppModel {
    func openTracker() async throws {
        let tracker = tracker
        guard settings.trackingMode != .off, let product = glassesProductID else {
            trackerQueue.async { tracker.close() }
            return
        }
        let sixDoF = settings.trackingMode == .sixDoF
        let info: TrackerInfo = try await withCheckedThrowingContinuation { continuation in
            trackerQueue.async {
                do {
                    try tracker.open(productID: product, sixDoF: sixDoF)
                    continuation.resume(returning: tracker.info)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        setTrackerInfo(info)
    }

    func reopenTracker() {
        Task {
            do {
                try await openTracker()
                recentreWhenSettled()
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    /// A freshly started tracker spends its first moments aligning to gravity, and a
    /// centre taken then ends up off to one side. Waits until the reported orientation
    /// stops drifting while the gyroscope says the head is still, three seconds at most.
    func waitForTrackerToSettle() async {
        guard settings.trackingMode != .off, tracker.isOpen else { return }
        var previous = tracker.sample(prediction: 0)?.pose.orientation
        var calmChecks = 0
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(100))
            guard phase == .starting else { return }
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

    /// After the tracker is reopened while showing: recentre at once and again when it has settled.
    func recentreWhenSettled() {
        recentre()
        Task {
            for delay in [0.5, 1.0] {
                try? await Task.sleep(for: .seconds(delay))
                guard isShowing else { return }
                recentre()
            }
        }
    }
}
