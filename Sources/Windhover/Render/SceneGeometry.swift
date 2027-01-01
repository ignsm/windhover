import Foundation
import simd

struct SceneLayout {
    var displaySize = SIMD2<Double>(1920, 1200)
    var diagonalFOVDegrees = 52.0
    var textureSize = SIMD2<Double>(1920, 1200)
    var pointSize = SIMD2<Double>(1920, 1200)
    var zoom = 1.0
    var distance = 1.5
    var projection = ProjectionMode.perspective
    var rollCompensation = true
    var upright = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)

    var focalLength: Double {
        simd_length(displaySize) / 2 / tan(radians(diagonalFOVDegrees) / 2)
    }

    var displayCentre: SIMD2<Double> { displaySize / 2 }

    var pixelsPerTexel: Double { pointSize.x * zoom / textureSize.x }
}

struct ScreenMapping {
    var matrix = matrix_identity_double3x3
    var isVisible = true

    func tilted(by angle: Double, around centre: SIMD2<Double>) -> ScreenMapping {
        guard angle != 0 else { return self }
        let c = cos(angle), s = sin(angle)
        let back = simd_double3x3(rows: [SIMD3(c, s, centre.x - c * centre.x - s * centre.y),
                                         SIMD3(-s, c, centre.y + s * centre.x - c * centre.y),
                                         SIMD3(0, 0, 1)])
        return ScreenMapping(matrix: matrix * back, isVisible: isVisible)
    }

    func texel(at pixel: SIMD2<Double>) -> SIMD2<Double> {
        let h = matrix * SIMD3(pixel.x, pixel.y, 1)
        return SIMD2(h.x, h.y) / h.z
    }

    func snapped(at pixel: SIMD2<Double>, target: SIMD2<Double>? = nil) -> (mapping: ScreenMapping, target: SIMD2<Double>)? {
        let origin = texel(at: pixel)
        let dx = texel(at: pixel + SIMD2(1, 0)) - origin
        let dy = texel(at: pixel + SIMD2(0, 1)) - origin
        let jacobian = simd_double2x2(columns: (dx, dy))
        guard abs(jacobian.determinant) > 1e-9 else { return nil }
        var goal = SIMD2(origin.x.rounded(), origin.y.rounded())
        if let target, simd_reduce_max(simd_abs(origin - target)) < 0.75 { goal = target }
        let shift = jacobian.inverse * (goal - origin)
        guard simd_reduce_max(simd_abs(shift)) <= 1.5 else { return nil }
        let translate = simd_double3x3(rows: [SIMD3(1, 0, shift.x), SIMD3(0, 1, shift.y), SIMD3(0, 0, 1)])
        return (ScreenMapping(matrix: matrix * translate, isVisible: isVisible), goal)
    }
}

enum SceneGeometry {
    static func anchor(for head: Pose) -> Pose {
        Pose(orientation: simd_quatd(yaw: head.orientation.yaw, pitch: head.orientation.pitch),
             position: head.position)
    }

    static func visibleShare(centre: SIMD2<Double>, layout: SceneLayout) -> Double {
        let size = layout.pointSize * layout.zoom
        let low = simd_max(centre - size / 2, .zero)
        let high = simd_min(centre + size / 2, layout.displaySize)
        let overlap = simd_max(high - low, .zero)
        let whole = simd_min(size, layout.displaySize)
        guard whole.x > 0, whole.y > 0 else { return 0 }
        return overlap.x * overlap.y / (whole.x * whole.y)
    }

    static let leashVisibleShare = 0.4
    static let roomFadeShare = 0.15
    static let latestRoomThresholdOnLeash = 1 - leashVisibleShare - roomFadeShare

    static func roomOpacity(visibleShare: Double, threshold: Double) -> Double {
        let away = min(max((1 - visibleShare - threshold) / roomFadeShare, 0), 1)
        return away * away * (3 - 2 * away)
    }

    static func leashed(anchor: Pose, head: Pose, layout: SceneLayout,
                        neighbours: (left: Bool, right: Bool) = (false, false)) -> Pose {
        let half = layout.pointSize * layout.zoom / 2
        let limit = layout.displaySize / 2 + half * (1 - 2 * leashVisibleShare)
        let f = layout.focalLength
        var result = anchor
        let apart = anchor.orientation.angle(to: head.orientation)
        if apart > radians(60) {
            let turned = simd_slerp(anchor.orientation, head.orientation, 1 - radians(60) / apart)
            result = Pose(orientation: simd_quatd(yaw: turned.yaw, pitch: turned.pitch), position: anchor.position)
        }
        for _ in 0..<6 {
            guard let centre = projectedCentre(head: head, anchor: result, layout: layout) else {
                return self.anchor(for: head)
            }
            let offset = centre - layout.displayCentre
            var allowed = simd_clamp(offset, -limit, limit)
            if (offset.x > 0 && neighbours.left) || (offset.x < 0 && neighbours.right) { allowed.x = offset.x }
            guard simd_length(offset - allowed) > 1e-3 else { break }
            let yaw = result.orientation.yaw + atan(offset.x / f) - atan(allowed.x / f)
            let turn = atan(offset.y / f) - atan(allowed.y / f)
            let pitch = min(max(result.orientation.pitch + turn, radians(-80)), radians(80))
            result = Pose(orientation: simd_quatd(yaw: yaw, pitch: pitch), position: anchor.position)
        }
        return result
    }

    static func renderOrientation(_ head: Pose, layout: SceneLayout) -> simd_quatd {
        guard !layout.rollCompensation else { return head.orientation }
        let seen = layout.upright.inverse * head.orientation
        return layout.upright * simd_quatd(yaw: seen.yaw, pitch: seen.pitch)
    }

    static func headLocked(layout: SceneLayout) -> ScreenMapping {
        flat(centre: layout.displayCentre, roll: 0, scale: layout.pixelsPerTexel, layout: layout)
    }

    static func projectedCentre(head: Pose, anchor: Pose, layout: SceneLayout) -> SIMD2<Double>? {
        let centre = anchor.position + anchor.orientation.act(SIMD3(0, 0, -layout.distance))
        let local = renderOrientation(head, layout: layout).inverse.act(centre - head.position)
        guard local.z < -1e-6 else { return nil }
        let f = layout.focalLength
        return layout.displayCentre + SIMD2(f * local.x / -local.z, -f * local.y / -local.z)
    }

    static func mapping(head: Pose, anchor: Pose, layout: SceneLayout) -> ScreenMapping {
        switch layout.projection {
        case .perspective: perspective(head: head, anchor: anchor, layout: layout)
        case .flatPan: flatPan(head: head, anchor: anchor, layout: layout)
        }
    }

    private static func perspective(head: Pose, anchor: Pose, layout: SceneLayout) -> ScreenMapping {
        let f = layout.focalLength
        let ex = anchor.orientation.act(SIMD3(1, 0, 0))
        let ey = anchor.orientation.act(SIMD3(0, 1, 0))
        let n = anchor.orientation.act(SIMD3(0, 0, 1))
        let centre = anchor.position - n * layout.distance
        let toViewer = head.position - centre
        let depth = simd_dot(-toViewer, n)
        guard depth < -1e-6 else { return ScreenMapping(isVisible: false) }

        let texelMetres = layout.distance / f * layout.pixelsPerTexel
        let rowU = simd_dot(toViewer, ex) * n + depth * ex + layout.textureSize.x / 2 * texelMetres * n
        let rowV = -(simd_dot(toViewer, ey) * n + depth * ey) + layout.textureSize.y / 2 * texelMetres * n
        let rowW = texelMetres * n
        let world = simd_double3x3(rows: [rowU, rowV, rowW])
        let rotation = simd_double3x3(renderOrientation(head, layout: layout))
        let c = layout.displayCentre
        let pixelToRay = simd_double3x3(rows: [SIMD3(1, 0, -c.x), SIMD3(0, -1, c.y), SIMD3(0, 0, -f)])
        return ScreenMapping(matrix: -1 * (world * rotation * pixelToRay))
    }

    private static func flatPan(head: Pose, anchor: Pose, layout: SceneLayout) -> ScreenMapping {
        guard let centre = projectedCentre(head: head, anchor: anchor, layout: layout) else {
            return ScreenMapping(isVisible: false)
        }
        let orientation = renderOrientation(head, layout: layout)
        let right = orientation.inverse.act(anchor.orientation.act(SIMD3(1, 0, 0)))
        let monitorCentre = anchor.position + anchor.orientation.act(SIMD3(0, 0, -layout.distance))
        let range = simd_distance(monitorCentre, head.position)
        let scale = layout.pixelsPerTexel * layout.distance / max(range, 1e-6)
        let roll = layout.rollCompensation ? atan2(right.y, right.x) : 0
        return flat(centre: centre, roll: roll, scale: scale, layout: layout)
    }

    private static func flat(centre: SIMD2<Double>, roll: Double, scale: Double, layout: SceneLayout) -> ScreenMapping {
        let c = cos(roll) / scale, s = sin(roll) / scale
        let half = layout.textureSize / 2
        let rowU = SIMD3(c, -s, -(c * centre.x - s * centre.y) + half.x)
        let rowV = SIMD3(s, c, -(s * centre.x + c * centre.y) + half.y)
        return ScreenMapping(matrix: simd_double3x3(rows: [rowU, rowV, SIMD3(0, 0, 1)]))
    }
}
