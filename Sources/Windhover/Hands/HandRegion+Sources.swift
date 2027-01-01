import simd

extension HandRegion {
    private static let palmTarget = 90.0
    private static let palmScale = 2.6
    private static let palmShift = -0.5
    private static let handTarget = Double.pi / 2
    private static let handScale = 2.0
    private static let handShift = -0.1
    private static let indexKnuckle = 5
    private static let middleKnuckle = 9
    private static let ringKnuckle = 13
    private static let steadyPoints = [0, 1, 2, 3, 5, 6, 9, 10, 13, 14, 17, 18]

    init(palm: Palm) {
        let angle = Self.rotation(from: palm.wrist, to: palm.middleKnuckle, target: Self.palmTarget)
        self.init(centre: (palm.low + palm.high) / 2, size: palm.size, rotation: angle,
                  scale: Self.palmScale, shift: Self.palmShift)
    }

    init(handPoints points: [SIMD2<Double>]) {
        let middle = ((points[Self.indexKnuckle] + points[Self.ringKnuckle]) / 2 + points[Self.middleKnuckle]) / 2
        let angle = Self.rotation(from: points[0], to: middle, target: Self.handTarget)
        let upright = Self.steadyPoints.map { Self.turned(points[$0], by: -angle) }
        let low = upright.dropFirst().reduce(upright[0], simd_min)
        let high = upright.dropFirst().reduce(upright[0], simd_max)
        self.init(centre: Self.turned((low + high) / 2, by: angle), size: high - low, rotation: angle,
                  scale: Self.handScale, shift: Self.handShift)
    }

    private init(centre: SIMD2<Double>, size: SIMD2<Double>, rotation: Double, scale: Double, shift: Double) {
        self.init(centre: centre + Self.turned(SIMD2(0, size.y * shift), by: rotation),
                  side: size.max() * scale, rotation: rotation)
    }
}
