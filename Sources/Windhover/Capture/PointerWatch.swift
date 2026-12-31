import CoreGraphics

struct PointerWatch {
    static let patience = 1.0
    static let pauseAfterRestart = 5.0

    private var last: CGPoint?
    private var since: Double?
    private var restartedAt = -Double.infinity

    mutating func movingSince(pointer: CGPoint, now: Double) -> Double? {
        defer { last = pointer }
        guard let last, last != pointer else {
            since = nil
            return nil
        }
        since = since ?? now
        return since
    }

    func isStalled(lastFrame: Double, movingSince: Double, now: Double) -> Bool {
        now - movingSince > Self.patience && lastFrame < movingSince && now - restartedAt > Self.pauseAfterRestart
    }

    mutating func restarted(at now: Double) {
        restartedAt = now
        since = nil
    }
}
