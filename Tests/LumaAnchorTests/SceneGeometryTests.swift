import simd
import XCTest
@testable import LumaAnchor

final class SceneGeometryTests: XCTestCase {
    private func assertEqual(_ a: SIMD2<Double>, _ b: SIMD2<Double>, accuracy: Double,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.x, b.x, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: accuracy, file: file, line: line)
    }

    func testHeadOnPerspectiveIsOneToOne() {
        let layout = SceneLayout()
        let mapping = SceneGeometry.mapping(head: .identity, anchor: .identity, layout: layout)
        for pixel in [SIMD2<Double>(0, 0), SIMD2(960, 600), SIMD2(1919.5, 0.5), SIMD2(300, 1100)] {
            assertEqual(mapping.texel(at: pixel), pixel, accuracy: 1e-6)
        }
    }

    func testZoomScalesAboutTheCentre() {
        var layout = SceneLayout()
        layout.zoom = 2
        let mapping = SceneGeometry.mapping(head: .identity, anchor: .identity, layout: layout)
        assertEqual(mapping.texel(at: SIMD2(960, 600)), SIMD2(960, 600), accuracy: 1e-6)
        assertEqual(mapping.texel(at: SIMD2(1060, 600)), SIMD2(1010, 600), accuracy: 1e-6)
    }

    func testTurningRightMovesTheMonitorLeftByFocalLengthTimesTangent() {
        let layout = SceneLayout()
        let head = Pose(orientation: simd_quatd(yaw: radians(-5), pitch: 0), position: .zero)
        let centre = SceneGeometry.projectedCentre(head: head, anchor: .identity, layout: layout)!
        XCTAssertEqual(centre.x, 960 - layout.focalLength * tan(radians(5)), accuracy: 1e-6)
        XCTAssertEqual(centre.y, 600, accuracy: 1e-6)
        let mapping = SceneGeometry.mapping(head: head, anchor: .identity, layout: layout)
        assertEqual(mapping.texel(at: centre), SIMD2(960, 600), accuracy: 1e-6)
    }

    func testLookingUpMovesTheMonitorDown() {
        let layout = SceneLayout()
        let head = Pose(orientation: simd_quatd(yaw: 0, pitch: radians(4)), position: .zero)
        let centre = SceneGeometry.projectedCentre(head: head, anchor: .identity, layout: layout)!
        XCTAssertGreaterThan(centre.y, 600)
    }

    func testRecentreAnchorIgnoresRollAndPutsTheMonitorAhead() {
        let tilted = simd_quatd(yaw: radians(30), pitch: radians(-8)) * simd_quatd(angle: radians(12), axis: SIMD3(0, 0, 1))
        let head = Pose(orientation: tilted, position: SIMD3(0.1, 0.2, 0.3))
        let anchor = SceneGeometry.anchor(for: head)
        XCTAssertEqual(degrees(anchor.orientation.roll), 0, accuracy: 1e-9)
        XCTAssertEqual(degrees(head.orientation.roll), 12, accuracy: 1e-6)
        let centre = SceneGeometry.projectedCentre(head: head, anchor: anchor, layout: SceneLayout())!
        assertEqual(centre, SIMD2(960, 600), accuracy: 1e-6)
    }

    func testMovingCloserIn6DoFEnlargesTheMonitor() {
        var layout = SceneLayout()
        layout.distance = 2
        let near = Pose(orientation: .identity, position: SIMD3(0, 0, -1))
        let mapping = SceneGeometry.mapping(head: near, anchor: .identity, layout: layout)
        // Half the distance: 100 display pixels now cover 50 texels.
        assertEqual(mapping.texel(at: SIMD2(1060, 600)), SIMD2(1010, 600), accuracy: 1e-6)
    }

    func testMonitorBehindTheViewerIsNotDrawn() {
        let layout = SceneLayout()
        let head = Pose(orientation: simd_quatd(yaw: radians(180), pitch: 0), position: .zero)
        XCTAssertNil(SceneGeometry.projectedCentre(head: head, anchor: .identity, layout: layout))
        XCTAssertFalse(SceneGeometry.mapping(head: Pose(orientation: .identity, position: SIMD3(0, 0, -3)),
                                             anchor: .identity, layout: layout).isVisible)
    }

    func testPixelSnapPutsATexelCornerOnThePixelCornerWithASubPixelShift() {
        var layout = SceneLayout()
        layout.projection = .flatPan
        let head = Pose(orientation: simd_quatd(yaw: radians(1.2345), pitch: radians(-0.777)), position: .zero)
        let free = SceneGeometry.mapping(head: head, anchor: .identity, layout: layout)
        let snapped = free.snapped(at: layout.displayCentre)!.mapping
        let texel = snapped.texel(at: layout.displayCentre)
        assertEqual(texel, SIMD2(texel.x.rounded(), texel.y.rounded()), accuracy: 1e-9)
        let moved = simd_abs(free.texel(at: layout.displayCentre) - texel)
        XCTAssertLessThanOrEqual(simd_reduce_max(moved), 0.5 + 1e-9)
        XCTAssertGreaterThan(simd_reduce_max(moved), 1e-6, "the unsnapped mapping was off the grid")
    }

    func testHeadLockedOddSizeNeedsSnapToAvoidHalfTexelBlur() {
        var layout = SceneLayout()
        layout.textureSize = SIMD2(1728, 1117)
        layout.pointSize = layout.textureSize
        let mapping = SceneGeometry.headLocked(layout: layout)
        XCTAssertEqual(mapping.texel(at: SIMD2(960, 600)).y, 558.5, accuracy: 1e-9)
        let snapped = mapping.snapped(at: layout.displayCentre)!.mapping
        let y = snapped.texel(at: SIMD2(960, 600)).y
        XCTAssertEqual(y, y.rounded(), accuracy: 1e-9)
    }

    func testMagnifierReplacesTheNormalSizeWhileOn() {
        var settings = Settings()
        settings.zoom = 0.5
        XCTAssertEqual(settings.effectiveZoom, 0.5)
        XCTAssertEqual(settings.distanceMetres, 4.0, accuracy: 1e-9)
        settings.magnifierOn = true
        XCTAssertEqual(settings.effectiveZoom, 1.5)
        settings.magnifierOn = false
        XCTAssertEqual(settings.effectiveZoom, 0.5)
    }

    func testSettingsSurviveARoundTripAndOldFiles() throws {
        var settings = Settings()
        settings.zoom = 0.65
        settings.magnifierOn = true
        settings.preset = .custom
        settings.customStabilization.lockBreakDegrees = 0.3
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded, settings)
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"zoom": 9, "trackingMode": "sixDoF"}"#.utf8))
        XCTAssertEqual(old.zoom, 1.0)
        XCTAssertEqual(old.trackingMode, .sixDoF)
        XCTAssertEqual(old.sampling, Settings().sampling)
    }
}

final class LeashTests: XCTestCase {
    private func layout(zoom: Double) -> SceneLayout {
        var layout = SceneLayout()
        layout.zoom = zoom
        return layout
    }

    private func head(yaw: Double, pitch: Double = 0) -> Pose {
        Pose(orientation: simd_quatd(yaw: radians(yaw), pitch: radians(pitch)), position: .zero)
    }

    /// Distance from the display centre at which two fifths of the monitor is still in view.
    private func limit(_ layout: SceneLayout) -> SIMD2<Double> {
        layout.displaySize / 2 + layout.pointSize * layout.zoom / 2 * 0.2
    }

    func testMonitorStaysAtHomeWhileEnoughOfItIsInView() {
        for zoom in [0.5, 1.0, 2.0] {
            let drawn = SceneGeometry.leashed(anchor: .identity, head: head(yaw: -15, pitch: 8), layout: layout(zoom: zoom))
            XCTAssertEqual(drawn, .identity)
        }
    }

    func testTurningFarKeepsTwoFifthsOfTheMonitorInView() {
        let layout = layout(zoom: 1)
        for yaw in [-50.0, -85.0, -120.0, 170.0] {
            let drawn = SceneGeometry.leashed(anchor: .identity, head: head(yaw: yaw), layout: layout)
            let centre = SceneGeometry.projectedCentre(head: head(yaw: yaw), anchor: drawn, layout: layout)!
            XCTAssertEqual(abs(centre.x - 960), limit(layout).x, accuracy: 0.5, "yaw \(yaw)")
            XCTAssertEqual(centre.y, 600, accuracy: 0.5, "yaw \(yaw)")
        }
    }

    func testMonitorComesOutOnTheSideItWasLeftOn() {
        let layout = layout(zoom: 1)
        let left = SceneGeometry.projectedCentre(head: head(yaw: -70), anchor: .identity, layout: layout)!
        let drawn = SceneGeometry.leashed(anchor: .identity, head: head(yaw: -120), layout: layout)
        let centre = SceneGeometry.projectedCentre(head: head(yaw: -120), anchor: drawn, layout: layout)!
        XCTAssertEqual((centre.x - 960).sign, (left.x - 960).sign)
    }

    func testLookingUpKeepsTwoFifthsInView() {
        let layout = layout(zoom: 1)
        let drawn = SceneGeometry.leashed(anchor: .identity, head: head(yaw: 0, pitch: 50), layout: layout)
        let centre = SceneGeometry.projectedCentre(head: head(yaw: 0, pitch: 50), anchor: drawn, layout: layout)!
        XCTAssertEqual(abs(centre.y - 600), limit(layout).y, accuracy: 0.5)
    }

    func testLookingBackFindsTheMonitorAtHome() {
        let layout = layout(zoom: 1)
        _ = SceneGeometry.leashed(anchor: .identity, head: head(yaw: -120), layout: layout)
        XCTAssertEqual(SceneGeometry.leashed(anchor: .identity, head: head(yaw: 2), layout: layout), .identity)
    }
}

final class VisibleShareTests: XCTestCase {
    func testShareFollowsHowMuchOfTheMonitorIsOnTheDisplay() {
        var layout = SceneLayout()
        layout.zoom = 1
        let size = layout.pointSize
        XCTAssertEqual(SceneGeometry.visibleShare(centre: layout.displayCentre, layout: layout), 1, accuracy: 1e-9)
        // Centre on the left edge: the right half is on the display.
        XCTAssertEqual(SceneGeometry.visibleShare(centre: SIMD2(0, 600), layout: layout), 0.5, accuracy: 1e-9)
        XCTAssertEqual(SceneGeometry.visibleShare(centre: SIMD2(-size.x, 600), layout: layout), 0, accuracy: 1e-9)
    }

    func testMonitorLargerThanTheDisplayCountsAsFullyInViewWhileItCoversIt() {
        var layout = SceneLayout()
        layout.zoom = 2
        XCTAssertEqual(SceneGeometry.visibleShare(centre: SIMD2(700, 500), layout: layout), 1, accuracy: 1e-9)
    }
}
