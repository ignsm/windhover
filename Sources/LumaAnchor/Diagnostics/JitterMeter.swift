import Foundation
import simd

/// Measures how much a point on the display wanders over a short window.
/// Fed with the projected monitor centre in display pixels, it gives the
/// micro-jitter the eye would see with the head held still.
struct JitterMeter {
    struct Reading: Equatable {
        /// RMS distance from the window mean, pixels.
        var rms = 0.0
        /// Largest extent of the cloud along either axis, pixels.
        var peakToPeak = 0.0
    }

    private var samples: [SIMD2<Double>] = []
    private var next = 0
    private let capacity: Int

    init(capacity: Int = 60) {
        self.capacity = max(capacity, 2)
        samples.reserveCapacity(self.capacity)
    }

    mutating func reset() {
        samples.removeAll(keepingCapacity: true)
        next = 0
    }

    mutating func add(_ point: SIMD2<Double>) {
        if samples.count < capacity {
            samples.append(point)
        } else {
            samples[next] = point
            next = (next + 1) % capacity
        }
    }

    var reading: Reading {
        guard samples.count > 1 else { return Reading() }
        let mean = samples.reduce(SIMD2<Double>(repeating: 0), +) / Double(samples.count)
        var sumSquares = 0.0
        var low = samples[0], high = samples[0]
        for sample in samples {
            sumSquares += simd_length_squared(sample - mean)
            low = simd_min(low, sample)
            high = simd_max(high, sample)
        }
        return Reading(rms: sqrt(sumSquares / Double(samples.count)), peakToPeak: simd_reduce_max(high - low))
    }
}
