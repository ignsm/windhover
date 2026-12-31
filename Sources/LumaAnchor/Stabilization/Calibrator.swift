import Foundation
import simd

/// What a few seconds of holding the head naturally still looked like.
struct StillnessMeasurement: Equatable {
    /// Head speed that 95% of the samples stay under, degrees per second.
    var typicalSpeed = 0.0
    /// Largest angle between any sample and the average direction, degrees.
    var wander = 0.0
    var sampleCount = 0
}

/// Fits the rest thresholds to the wearer: natural tremor must count as rest
/// and must not open the lock, while a deliberate turn still does at once.
enum Calibrator {
    static let duration = 5.0
    static let sampleRate = 100.0

    /// Blocks for `duration` seconds while reading the tracker. Call off the main thread.
    static func measure(tracker: HeadTracker, progress: (Double) -> Void) -> StillnessMeasurement? {
        var speeds: [Double] = []
        var orientations: [simd_quatd] = []
        let total = Int(duration * sampleRate)
        for index in 0..<total {
            if let sample = tracker.sample(prediction: 0) {
                orientations.append(sample.pose.orientation)
                speeds.append(degrees(Double(tracker.imuState().angularSpeed)))
            }
            if index % 10 == 0 { progress(Double(index) / Double(total)) }
            Thread.sleep(forTimeInterval: 1 / sampleRate)
        }
        return summarize(speeds: speeds, orientations: orientations)
    }

    static func summarize(speeds: [Double], orientations: [simd_quatd]) -> StillnessMeasurement? {
        guard speeds.count >= 50, let first = orientations.first else { return nil }
        let sorted = speeds.sorted()
        let typical = sorted[min(Int(Double(sorted.count) * 0.95), sorted.count - 1)]
        let sum = orientations.reduce(simd_double4(repeating: 0)) { $0 + $1.aligned(with: first).vector }
        let mean = simd_quatd(vector: simd_normalize(sum))
        let wander = orientations.map { degrees($0.angle(to: mean)) }.max() ?? 0
        return StillnessMeasurement(typicalSpeed: typical, wander: wander, sampleCount: speeds.count)
    }

    /// Parameters for the Custom preset, starting from `base`.
    static func parameters(for measurement: StillnessMeasurement,
                           base: StabilizationParams = .medium) -> StabilizationParams {
        var params = base
        params.oneEuroEnabled = true
        params.deadZoneEnabled = true
        params.deadZoneAuto = true
        params.hysteresisEnabled = true
        params.lockEnabled = true
        params.pixelSnapEnabled = true
        params.adaptivePrediction = true
        params.restEnterDegPerSec = clamp(measurement.typicalSpeed * 1.3, 0.6, 5)
        params.restExitDegPerSec = clamp(params.restEnterDegPerSec * 2.2, 1.5, 11)
        // The lock must survive the whole tremor: twice the largest excursion from the average.
        params.lockBreakDegrees = clamp(measurement.wander * 2 * 1.25, 0.1, 0.6)
        return params
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(max(value, low), high)
    }
}
