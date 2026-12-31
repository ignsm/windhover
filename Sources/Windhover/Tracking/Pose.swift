import Foundation
import simd

struct Pose: Equatable {
    var orientation = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)
    var position = SIMD3<Double>(repeating: 0)

    static let identity = Pose()
}

extension simd_quatd {
    static let identity = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)

    func angle(to other: simd_quatd) -> Double {
        let d = min(abs(simd_dot(vector, other.vector)), 1)
        return 2 * acos(d)
    }

    func aligned(with reference: simd_quatd) -> simd_quatd {
        simd_dot(vector, reference.vector) < 0 ? simd_quatd(vector: -vector) : self
    }

    var yaw: Double {
        let forward = act(SIMD3(0, 0, -1))
        return atan2(-forward.x, -forward.z)
    }

    var pitch: Double {
        let forward = act(SIMD3(0, 0, -1))
        return asin(min(max(forward.y, -1), 1))
    }

    var roll: Double {
        let level = simd_quatd(yaw: yaw, pitch: pitch)
        let right = level.inverse.act(act(SIMD3(1, 0, 0)))
        return atan2(right.y, right.x)
    }

    init(yaw: Double, pitch: Double) {
        let yawRotation = simd_quatd(angle: yaw, axis: SIMD3(0, 1, 0))
        let pitchRotation = simd_quatd(angle: pitch, axis: SIMD3(1, 0, 0))
        self = yawRotation * pitchRotation
    }
}

func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
