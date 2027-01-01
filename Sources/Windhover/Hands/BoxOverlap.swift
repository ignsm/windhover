import simd

enum BoxOverlap {
    static func share(low: SIMD2<Double>, high: SIMD2<Double>,
                      otherLow: SIMD2<Double>, otherHigh: SIMD2<Double>) -> Double {
        let common = simd_min(high, otherHigh) - simd_max(low, otherLow)
        guard common.x > 0, common.y > 0 else { return 0 }
        let shared = area(common)
        let whole = area(high - low) + area(otherHigh - otherLow) - shared
        return whole > 0 ? shared / whole : 0
    }

    private static func area(_ size: SIMD2<Double>) -> Double { size.x * size.y }
}
