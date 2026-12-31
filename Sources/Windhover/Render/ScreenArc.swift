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
        let turn = simd_quatd(angle: -Double(slot) * step, axis: SIMD3(0, 1, 0))
        return Pose(orientation: turn * base.orientation, position: base.position)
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
        let held = SceneGeometry.leashed(anchor: pose(base: anchor, slot: slot, step: step), head: head,
                                         layout: layouts[nearest],
                                         neighbours: (used.contains(slot - 1), used.contains(slot + 1)))
        return pose(base: held, slot: -slot, step: step)
    }

    private static func facing(_ gaze: SIMD3<Double>, _ pose: Pose) -> Double {
        simd_dot(gaze, pose.orientation.act(SIMD3(0, 0, -1)))
    }
}
