import Foundation
import simd

/// Head pose in the SDK's OpenGL frame: x right, y up, z backward.
struct Pose: Equatable {
    var orientation = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)
    var position = SIMD3<Double>(repeating: 0)

    static let identity = Pose()
}

extension simd_quatd {
    static let identity = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)

    /// Rotation angle between two orientations, radians, in 0...pi.
    func angle(to other: simd_quatd) -> Double {
        let d = min(abs(simd_dot(vector, other.vector)), 1)
        return 2 * acos(d)
    }

    /// The same rotation expressed on the hemisphere of `reference`,
    /// so interpolation takes the short way round.
    func aligned(with reference: simd_quatd) -> simd_quatd {
        simd_dot(vector, reference.vector) < 0 ? simd_quatd(vector: -vector) : self
    }

    /// Yaw about the world up axis, radians.
    var yaw: Double {
        let forward = act(SIMD3(0, 0, -1))
        return atan2(-forward.x, -forward.z)
    }

    /// Pitch above the horizon, radians.
    var pitch: Double {
        let forward = act(SIMD3(0, 0, -1))
        return asin(min(max(forward.y, -1), 1))
    }

    /// Roll about the viewing axis, radians.
    var roll: Double {
        let level = simd_quatd(yaw: yaw, pitch: pitch)
        let right = level.inverse.act(act(SIMD3(1, 0, 0)))
        return atan2(right.y, right.x)
    }

    /// Orientation that looks along the given yaw and pitch with a level horizon.
    init(yaw: Double, pitch: Double) {
        let yawRotation = simd_quatd(angle: yaw, axis: SIMD3(0, 1, 0))
        let pitchRotation = simd_quatd(angle: pitch, axis: SIMD3(1, 0, 0))
        self = yawRotation * pitchRotation
    }
}

func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
