import simd
import XCTest
@testable import LumaAnchor

final class StabilizerTests: XCTestCase {
    private let dt = 1.0 / 120

    private func head(yawDegrees: Double) -> Pose {
        Pose(orientation: simd_quatd(yaw: radians(yawDegrees), pitch: 0), position: .zero)
    }

    /// Deterministic noise in -1...1.
    private func noise(_ index: Int) -> Double {
        sin(Double(index) * 12.9898) * 0.6 + sin(Double(index) * 78.233) * 0.4
    }

    func testOffPassesThePoseThroughUnchanged() {
        var stabilizer = Stabilizer()
        for index in 0..<200 {
            let raw = head(yawDegrees: noise(index) * 0.05)
            let output = stabilizer.process(raw: raw, speed: 0, dt: dt, params: .off)
            XCTAssertEqual(output.pose, raw)
            XCTAssertFalse(output.isLocked)
        }
    }

    func testRestLockFreezesANoisyStillHead() {
        var stabilizer = Stabilizer()
        var outputs: [Double] = []
        for index in 0..<600 {
            let raw = head(yawDegrees: 10 + noise(index) * 0.02)
            let output = stabilizer.process(raw: raw, speed: radians(0.3), dt: dt, params: .medium)
            if index >= 300 {
                XCTAssertTrue(output.isLocked)
                outputs.append(degrees(output.pose.orientation.yaw))
            }
        }
        XCTAssertEqual(outputs.max()!, outputs.min()!, accuracy: 1e-12, "a locked picture must not move at all")
    }

    func testRawNoiseWouldMoveThePictureWithoutStabilization() {
        var stabilizer = Stabilizer()
        var outputs: [Double] = []
        for index in 0..<600 {
            let raw = head(yawDegrees: 10 + noise(index) * 0.02)
            outputs.append(degrees(stabilizer.process(raw: raw, speed: radians(0.3), dt: dt, params: .off)
                    .pose.orientation.yaw))
        }
        XCTAssertGreaterThan(outputs.max()! - outputs.min()!, 0.03)
    }

    func testLockReleasesWithoutAJumpAndFollowsARealTurn() {
        var stabilizer = Stabilizer()
        var previous = 0.0
        for index in 0..<300 {
            previous = degrees(stabilizer.process(raw: head(yawDegrees: noise(index) * 0.01), speed: radians(0.2),
                                                  dt: dt, params: .medium).pose.orientation.yaw)
        }
        // Turn at 60 degrees per second for half a second.
        var yaw = 0.0
        var largestStep = 0.0
        for _ in 0..<60 {
            yaw += 60 * dt
            let output = stabilizer.process(raw: head(yawDegrees: yaw), speed: radians(60), dt: dt, params: .medium)
            XCTAssertFalse(output.isLocked)
            let now = degrees(output.pose.orientation.yaw)
            largestStep = max(largestStep, abs(now - previous))
            previous = now
        }
        XCTAssertLessThan(largestStep, 60 * dt * 1.6, "no jump when the lock opens")
        XCTAssertEqual(previous, yaw, accuracy: 0.6, "the picture keeps up with the head")
    }

    func testFollowingLagStaysSmallDuringASteadyTurn() {
        var stabilizer = Stabilizer()
        var yaw = 0.0
        var output = Stabilizer.Output()
        for _ in 0..<240 {
            yaw += 30 * dt
            output = stabilizer.process(raw: head(yawDegrees: yaw), speed: radians(30), dt: dt, params: .medium)
        }
        XCTAssertEqual(degrees(output.pose.orientation.yaw), yaw, accuracy: 0.15)
    }

    func testRestDetectorUsesSeparateEnterAndExitThresholds() {
        var detector = RestDetector()
        for _ in 0..<10 { _ = detector.update(speed: 0.5, dt: 0.05, enter: 1, exit: 2, dwell: 0.2) }
        XCTAssertTrue(detector.isResting)
        XCTAssertTrue(detector.update(speed: 1.5, dt: 0.05, enter: 1, exit: 2, dwell: 0.2), "between thresholds rest holds")
        XCTAssertFalse(detector.update(speed: 2.5, dt: 0.05, enter: 1, exit: 2, dwell: 0.2))
        XCTAssertFalse(detector.update(speed: 1.5, dt: 0.05, enter: 1, exit: 2, dwell: 0.2), "between thresholds motion holds")
    }

    func testOneEuroFilterTakesTheShortWayAcrossTheQuaternionSignFlip() {
        var filter = OneEuroQuaternionFilter()
        let q = simd_quatd(yaw: radians(20), pitch: radians(5))
        _ = filter.filter(q, speed: 0, dt: dt, minCutoffHz: 1, beta: 0)
        let flipped = simd_quatd(vector: -q.vector)
        let output = filter.filter(flipped, speed: 0, dt: dt, minCutoffHz: 1, beta: 0)
        XCTAssertEqual(output.angle(to: q), 0, accuracy: 1e-9)
    }
}
