import Foundation

/// Frame rate and frame time over quarter-second windows.
struct FrameMeter {
    struct Reading {
        var framesPerSecond = 0.0
        /// Mean CPU time spent preparing and encoding a frame.
        var meanWorkMs = 0.0
        /// Longest gap between two frames in the window.
        var worstIntervalMs = 0.0
        var window = 0.25
    }

    static let windowSeconds = 0.25

    private var windowStart: Double?
    private var previousStart: Double?
    private var frames = 0
    private var workSum = 0.0
    private var worstInterval = 0.0

    mutating func add(frameStart: Double, frameEnd: Double) {
        if windowStart == nil { windowStart = frameStart }
        if let previousStart { worstInterval = max(worstInterval, frameStart - previousStart) }
        previousStart = frameStart
        frames += 1
        workSum += frameEnd - frameStart
    }

    /// Returns a reading and starts a new window once the current one is full.
    mutating func takeReading(now: Double) -> Reading? {
        guard let start = windowStart, now - start >= Self.windowSeconds, frames > 0 else { return nil }
        let elapsed = now - start
        let reading = Reading(framesPerSecond: Double(frames) / elapsed, meanWorkMs: workSum / Double(frames) * 1000,
                              worstIntervalMs: worstInterval * 1000, window: elapsed)
        windowStart = now
        frames = 0
        workSum = 0
        worstInterval = 0
        return reading
    }
}
