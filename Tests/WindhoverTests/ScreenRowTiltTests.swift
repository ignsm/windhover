import simd
import XCTest
@testable import Windhover

final class ScreenRowTiltTests: XCTestCase {
    private func layout() -> SceneLayout {
        var layout = SceneLayout()
        layout.pointSize = SIMD2(1728, 1117)
        layout.textureSize = SIMD2(1728, 1117)
        layout.projection = .perspective
        return layout
    }

    private func tilted(_ pitch: Double) -> Pose {
        Pose(orientation: simd_quatd(yaw: radians(25), pitch: radians(pitch)), position: .zero)
    }

    func testScreensOfATiltedRowStandInOneLine() {
        let step = ScreenArc.step(layout: layout())
        for pitch in [-20.0, 15, 30] {
            let base = tilted(pitch)
            let up = base.orientation.act(SIMD3(0, 1, 0))
            for slot in [-1, 1] {
                let side = ScreenArc.pose(base: base, slot: slot, step: step)
                XCTAssertEqual(simd_distance(side.orientation.act(SIMD3(0, 1, 0)), up), 0, accuracy: 1e-9)
            }
        }
    }

    func testNeighboursOfATiltedRowKeepTheSameGapFromTopToBottom() {
        let layout = layout()
        let step = ScreenArc.step(layout: layout)
        let half = tan((step - ScreenArc.gap) / 2) * layout.distance
        let base = tilted(20)
        let side = ScreenArc.pose(base: base, slot: 1, step: step)
        func corner(_ pose: Pose, _ x: Double, _ y: Double) -> SIMD3<Double> {
            pose.orientation.act(SIMD3(x * half, y * 0.4, -layout.distance))
        }
        let top = simd_distance(corner(base, 1, 1), corner(side, -1, 1))
        let bottom = simd_distance(corner(base, 1, -1), corner(side, -1, -1))
        XCTAssertEqual(top, bottom, accuracy: 1e-9)
        XCTAssertGreaterThan(top, 0)
    }

    func testTurningPastATiltedRowKeepsItLevel() {
        let layouts = [layout(), layout(), layout()]
        let step = degrees(ScreenArc.step(layout: layout()))
        let base = Pose(orientation: simd_quatd(yaw: 0, pitch: radians(15)), position: .zero)
        let far = Pose(orientation: simd_quatd(yaw: radians(-(step + 50)), pitch: radians(10)), position: .zero)
        let held = ScreenArc.leashed(anchor: base, head: far, layouts: layouts, slots: [0, 1, -1])
        XCTAssertGreaterThan(held.orientation.angle(to: base.orientation), radians(10))
        XCTAssertEqual(held.orientation.act(SIMD3(1, 0, 0)).y, 0, accuracy: 1e-9)
        let right = ScreenArc.pose(base: held, slot: 1, step: radians(step))
        let centre = SceneGeometry.projectedCentre(head: far, anchor: right, layout: layout())!
        let half = layout().pointSize / 2
        let limit = layout().displaySize / 2 + half * (1 - 2 * SceneGeometry.leashVisibleShare)
        XCTAssertLessThanOrEqual(abs(centre.x - 960), limit.x + 1)
        XCTAssertLessThanOrEqual(abs(centre.y - 600), limit.y + 1)
    }

    private func slope(ofScreen slot: Int, base: Pose, head: Pose) -> Double {
        var layout = layout()
        layout.rollCompensation = false
        layout.upright = base.orientation
        let screen = ScreenArc.pose(base: base, slot: slot, step: ScreenArc.step(layout: layout))
        let mapping = SceneGeometry.mapping(head: head, anchor: screen, layout: layout)
        let along = mapping.texel(at: SIMD2(1060, 600)) - mapping.texel(at: SIMD2(860, 600))
        return degrees(atan2(along.y, along.x))
    }

    func testEachScreenOfATiltedRowLooksUprightWhenFaced() {
        let base = Pose(orientation: simd_quatd(yaw: 0, pitch: radians(25)), position: .zero)
        let step = ScreenArc.step(layout: layout())
        for slot in [-1, 0, 1] {
            let screen = ScreenArc.pose(base: base, slot: slot, step: step)
            let facing = screen.orientation.act(SIMD3(0, 0, -1))
            let head = Pose(orientation: simd_quatd(yaw: atan2(-facing.x, -facing.z), pitch: asin(facing.y)),
                            position: .zero)
            XCTAssertEqual(slope(ofScreen: slot, base: base, head: head), 0, accuracy: 0.01, "slot \(slot)")
        }
    }

    func testATiltedScreenStaysUprightWhenTheHeadTurnsAside() {
        let base = Pose(orientation: simd_quatd(yaw: 0, pitch: radians(25)), position: .zero)
        let head = Pose(orientation: simd_quatd(yaw: radians(15), pitch: radians(25)), position: .zero)
        XCTAssertEqual(slope(ofScreen: 0, base: base, head: head), 0, accuracy: 0.5)
    }
}
