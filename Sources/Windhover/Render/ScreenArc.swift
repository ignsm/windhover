import Foundation
import simd

enum ScreenArc {
    static let gap = radians(2)

    static func slots(count: Int, mainIndex: Int) -> [Int] {
        let main = min(max(mainIndex, 0), max(count - 1, 0))
        let others = (0..<count).map { $0 - main }.filter { $0 != 0 }
            .sorted { abs($0) != abs($1) ? abs($0) < abs($1) : $0 > $1 }
        return [0] + others
    }

    static func step(layout: SceneLayout) -> Double {
        2 * atan(layout.pointSize.x * layout.zoom / 2 / layout.focalLength) + gap
    }

    static func pose(base: Pose, slot: Int, step: Double) -> Pose {
        Pose(orientation: base.orientation * turn(slot: slot, step: step), position: base.position)
    }

    static func leashed(anchor: Pose, head: Pose, layouts: [SceneLayout], slots: [Int]) -> Pose {
        guard let main = layouts.first else { return anchor }
        let step = step(layout: main)
        let gaze = head.orientation.act(SIMD3(0, 0, -1))
        let nearest = layouts.indices.max { first, second in
            facing(gaze, pose(base: anchor, slot: slots[first], step: step))
                < facing(gaze, pose(base: anchor, slot: slots[second], step: step))
        } ?? 0
        let slot = slots[nearest]
        let used = slots.prefix(layouts.count)
        let start = pose(base: anchor, slot: slot, step: step)
        let held = SceneGeometry.leashed(anchor: start, head: head, layout: layouts[nearest],
                                         neighbours: (used.contains(slot - 1), used.contains(slot + 1)))
        guard held.orientation.angle(to: start.orientation) > 1e-12 else { return anchor }
        return base(whoseSlot: slot, faces: held.orientation.act(SIMD3(0, 0, -1)), step: step,
                    position: held.position)
    }

    private static func turn(slot: Int, step: Double) -> simd_quatd {
        simd_quatd(angle: -Double(slot) * step, axis: SIMD3(0, 1, 0))
    }

    private static func base(whoseSlot slot: Int, faces direction: SIMD3<Double>, step: Double,
                             position: SIMD3<Double>) -> Pose {
        let inRow = turn(slot: slot, step: step).act(SIMD3(0, 0, -1))
        let forward = max(-inRow.z, 0.05)
        let pitch = min(max(asin(min(max(direction.y / forward, -1), 1)), radians(-80)), radians(80))
        let level = SIMD3(inRow.x, forward * sin(pitch), -forward * cos(pitch))
        let yaw = atan2(-direction.x, -direction.z) - atan2(-level.x, -level.z)
        return Pose(orientation: simd_quatd(yaw: yaw, pitch: pitch), position: position)
    }

    private static func facing(_ gaze: SIMD3<Double>, _ pose: Pose) -> Double {
        simd_dot(gaze, pose.orientation.act(SIMD3(0, 0, -1)))
    }
}
