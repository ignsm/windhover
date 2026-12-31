import CoreGraphics

struct PointerWatch {
    static let patience = 1.0
    static let pauseAfterRestart = 5.0
    static let attempts = 3

    private var last: CGPoint?
    private var display: CGDirectDisplayID?
    private var since: Double?
    private var restartedAt = -Double.infinity
    private var fruitlessRestarts = 0

    mutating func forgetMovement() {
        last = nil
        display = nil
        since = nil
    }

    mutating func movingSince(pointer: CGPoint, on display: CGDirectDisplayID, now: Double) -> Double? {
        defer {
            last = pointer
            self.display = display
        }
        guard let last, last != pointer, self.display == display else {
            since = nil
            return nil
        }
        since = since ?? now
        return since
    }

    mutating func isStalled(lastFrame: Double, movingSince: Double, now: Double) -> Bool {
        if lastFrame > restartedAt { fruitlessRestarts = 0 }
        return now - movingSince > Self.patience && lastFrame < movingSince
            && now - restartedAt > Self.pauseAfterRestart && fruitlessRestarts < Self.attempts
    }

    mutating func restarted(at now: Double) {
        restartedAt = now
        fruitlessRestarts += 1
        since = nil
    }
}
