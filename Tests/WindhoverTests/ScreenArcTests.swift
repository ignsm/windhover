import simd
import XCTest
@testable import Windhover

final class ScreenArcTests: XCTestCase {
    private func layout(zoom: Double = 1) -> SceneLayout {
        var layout = SceneLayout()
        layout.pointSize = SIMD2(1728, 1117)
        layout.textureSize = SIMD2(1728, 1117)
        layout.zoom = zoom
        layout.projection = .perspective
        return layout
    }

    private func head(yaw degrees: Double) -> Pose {
        Pose(orientation: simd_quatd(yaw: radians(degrees), pitch: 0), position: .zero)
    }

    private func centre(ofScreen index: Int, head: Pose, base: Pose = .identity) -> SIMD2<Double>? {
        let layout = layout()
        let slot = ScreenArc.slots(count: 3, mainIndex: 1)[index]
        let pose = ScreenArc.pose(base: base, slot: slot, step: ScreenArc.step(layout: layout))
        return SceneGeometry.projectedCentre(head: head, anchor: pose, layout: layout)
    }

    func testMainScreenStaysWhereASingleScreenIs() {
        let layout = layout()
        let single = SceneGeometry.mapping(head: head(yaw: 7), anchor: .identity, layout: layout)
        let main = ScreenArc.pose(base: .identity, slot: 0, step: ScreenArc.step(layout: layout))
        let inArc = SceneGeometry.mapping(head: head(yaw: 7), anchor: main, layout: layout)
        XCTAssertEqual(single.matrix, inArc.matrix)
    }

    func testSecondScreenIsOnTheRightAndThirdOnTheLeft() {
        XCTAssertEqual(centre(ofScreen: 0, head: head(yaw: 0))!.x, 960, accuracy: 1e-6)
        XCTAssertGreaterThan(centre(ofScreen: 1, head: head(yaw: 0))!.x, 1920)
        XCTAssertLessThan(centre(ofScreen: 2, head: head(yaw: 0))!.x, 0)
    }

    func testTurningByOneStepCentresTheNeighbour() {
        let step = degrees(ScreenArc.step(layout: layout()))
        let right = centre(ofScreen: 1, head: head(yaw: -step))!
        XCTAssertEqual(right.x, 960, accuracy: 1e-6)
        XCTAssertEqual(right.y, 600, accuracy: 1e-6)
        XCTAssertEqual(centre(ofScreen: 2, head: head(yaw: step))!.x, 960, accuracy: 1e-6)
    }

    func testNeighboursDoNotOverlap() {
        let layout = layout()
        let half = layout.pointSize.x / 2
        for yaw in stride(from: -40.0, through: 40.0, by: 5) {
            guard let main = centre(ofScreen: 0, head: head(yaw: yaw)),
                  let right = centre(ofScreen: 1, head: head(yaw: yaw)) else { continue }
            XCTAssertGreaterThan(right.x - half, main.x + half - 1, "yaw \(yaw)")
        }
    }

    func testStepShrinksWithTheScreen() {
        XCTAssertLessThan(ScreenArc.step(layout: layout(zoom: 0.5)), ScreenArc.step(layout: layout(zoom: 1)))
    }

    func testLookingAtAnyScreenOfTheGroupDoesNotDragIt() {
        let layouts = [layout(), layout(), layout()]
        let step = degrees(ScreenArc.step(layout: layout()))
        for yaw in [0, -step, step, -step / 2, step / 2] {
            let held = ScreenArc.leashed(anchor: .identity, head: head(yaw: yaw), layouts: layouts, slots: [0, 1, -1])
            XCTAssertEqual(held.orientation.angle(to: Pose.identity.orientation), 0, accuracy: 1e-9, "yaw \(yaw)")
        }
    }

    func testTurningPastTheLastScreenBringsTheGroupAlong() {
        let layouts = [layout(), layout(), layout()]
        let step = degrees(ScreenArc.step(layout: layout()))
        let far = head(yaw: -(step + 60))
        let held = ScreenArc.leashed(anchor: .identity, head: far, layouts: layouts, slots: [0, 1, -1])
        XCTAssertGreaterThan(held.orientation.angle(to: Pose.identity.orientation), radians(20))
        let right = centre(ofScreen: 1, head: far, base: held)!
        XCTAssertGreaterThanOrEqual(SceneGeometry.visibleShare(centre: right, layout: layout()),
                                    SceneGeometry.leashVisibleShare - 0.01)
    }

    func testOneScreenLeashEqualsThePlainLeash() {
        let far = head(yaw: -70)
        let plain = SceneGeometry.leashed(anchor: .identity, head: far, layout: layout())
        let arc = ScreenArc.leashed(anchor: .identity, head: far, layouts: [layout()], slots: [0])
        XCTAssertEqual(plain.orientation.angle(to: arc.orientation), 0, accuracy: 1e-12)
    }

    func testSlotsFollowThePlaceOfTheMainScreen() {
        XCTAssertEqual(ScreenArc.slots(count: 1, mainIndex: 0), [0])
        XCTAssertEqual(ScreenArc.slots(count: 2, mainIndex: 0), [0, 1])
        XCTAssertEqual(ScreenArc.slots(count: 2, mainIndex: 1), [0, -1])
        XCTAssertEqual(ScreenArc.slots(count: 3, mainIndex: 0), [0, 1, 2])
        XCTAssertEqual(ScreenArc.slots(count: 3, mainIndex: 1), [0, 1, -1])
        XCTAssertEqual(ScreenArc.slots(count: 3, mainIndex: 2), [0, -1, -2])
        XCTAssertEqual(ScreenArc.slots(count: 3, mainIndex: 9), [0, -1, -2])
    }

    func testMainScreenPlaceSurvivesAChangeOfScreenCount() {
        var settings = Settings()
        settings.screenCount = 3
        XCTAssertEqual(settings.screenSlots, [0, 1, -1])
        settings.mainScreenIndex = 2
        XCTAssertEqual(settings.mainScreenPosition, .right)
        XCTAssertEqual(settings.screenSlots, [0, -1, -2])
        settings.screenCount = 2
        XCTAssertEqual(settings.screenSlots, [0, -1])
        settings.mainScreenIndex = 0
        settings.screenCount = 3
        XCTAssertEqual(settings.screenSlots, [0, 1, 2])
        settings.screenCount = 1
        XCTAssertEqual(settings.screenSlots, [0])
    }

    func testWideScreensDoNotJumpBetweenNeighbours() {
        var wide = layout()
        wide.pointSize = SIMD2(3024, 1890)
        wide.textureSize = wide.pointSize
        let layouts = [wide, wide, wide]
        let step = degrees(ScreenArc.step(layout: wide))
        for yaw in stride(from: -step, through: step, by: step / 16) {
            let held = ScreenArc.leashed(anchor: .identity, head: head(yaw: yaw), layouts: layouts, slots: [0, 1, -1])
            XCTAssertEqual(held.orientation.angle(to: Pose.identity.orientation), 0, accuracy: 1e-9, "yaw \(yaw)")
        }
    }
}
