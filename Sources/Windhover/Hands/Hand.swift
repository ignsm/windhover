import Foundation
import simd

struct Hand: Equatable {
    var wrist: SIMD2<Double>
    var fingers: [[SIMD2<Double>]]
    var pinchDepth = 0.0

    var thumbTip: SIMD2<Double> { fingers[0].last ?? wrist }
    var indexTip: SIMD2<Double> { fingers[1].last ?? wrist }
    var size: Double { simd_distance(wrist, fingers[2].first ?? wrist) }
    var pinchPoint: SIMD2<Double> { (thumbTip + indexTip) / 2 }
    var pinchGap: Double { hypot(simd_distance(thumbTip, indexTip), pinchDepth) / max(size, 1e-6) }

    var isOpen: Bool {
        pinchGap > 0.5 && fingers.dropFirst().allSatisfy { finger in
            guard let tip = finger.last, finger.count > 1 else { return false }
            return simd_distance(tip, wrist) > simd_distance(finger[1], wrist) * 1.15
        }
    }

    var centre: SIMD2<Double> { (wrist + (fingers[2].first ?? wrist)) / 2 }
}
