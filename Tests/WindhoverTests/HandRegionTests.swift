import CoreVideo
import simd
import XCTest
@testable import Windhover

final class HandRegionTests: XCTestCase {
    private let uprightHand: [SIMD2<Double>] = {
        var points = Array(repeating: SIMD2(500.0, 500.0), count: Landmarks.count)
        points[0] = SIMD2(500, 600)
        for (index, x) in [(5, 460.0), (9, 500.0), (13, 540.0)] { points[index] = SIMD2(x, 400) }
        points[8] = SIMD2(500, 0)
        return points
    }()

    private func turnedHand(by angle: Double) -> [SIMD2<Double>] {
        uprightHand.map { SIMD2(500, 500) + HandRegion.turned($0 - 500, by: angle) }
    }

    func testRegionOfAnUprightHandIsTwiceItsPalmAndShiftedToTheFingers() {
        let region = HandRegion(handPoints: uprightHand)
        XCTAssertEqual(region.rotation, 0, accuracy: 1e-9)
        XCTAssertEqual(region.side, 400, accuracy: 1e-9)
        XCTAssertEqual(simd_distance(region.centre, SIMD2(500, 480)), 0, accuracy: 1e-9)
    }

    func testRegionTurnsWithTheHand() {
        for angle in [-2.5, -0.7, 0.4, 1.9] {
            let region = HandRegion(handPoints: turnedHand(by: angle))
            XCTAssertEqual(region.rotation, angle, accuracy: 1e-9)
            XCTAssertEqual(region.side, 400, accuracy: 1e-9)
            let centre = SIMD2(500, 500) + HandRegion.turned(SIMD2(0, -20), by: angle)
            XCTAssertEqual(simd_distance(region.centre, centre), 0, accuracy: 1e-9)
        }
    }

    func testRegionCornersLandInThePicture() {
        let region = HandRegion(centre: SIMD2(100, 50), side: 20, rotation: .pi / 2)
        XCTAssertEqual(simd_distance(region.picturePoint(SIMD2(0.5, 0.5)), SIMD2(100, 50)), 0, accuracy: 1e-9)
        XCTAssertEqual(simd_distance(region.picturePoint(SIMD2(0, 0)), SIMD2(110, 40)), 0, accuracy: 1e-9)
    }

    func testWholePictureRegionIsASquareAroundAWidePicture() {
        let region = HandRegion.whole(pictureSize: SIMD2(1920, 1080))
        XCTAssertEqual(region.picturePoint(SIMD2(0, 0)), SIMD2(0, -420))
        XCTAssertEqual(region.picturePoint(SIMD2(1, 1)), SIMD2(1920, 1500))
    }

    func testRegionFromAPalmIsScaledFromItsLongSide() {
        var keypoints = Array(repeating: SIMD2(100.0, 100.0), count: Palm.keypointCount)
        keypoints[0] = SIMD2(100, 150)
        let region = HandRegion(palm: Palm(low: SIMD2(80, 50), high: SIMD2(120, 150), keypoints: keypoints, score: 1))
        XCTAssertEqual(region.side, 260, accuracy: 1e-9)
        XCTAssertEqual(simd_distance(region.centre, SIMD2(100, 100)), 50, accuracy: 1e-9)
    }

    func testRegionFromAnUprightPalmKeepsTheTiltOfTheOriginalPipeline() {
        var keypoints = Array(repeating: SIMD2(100.0, 100.0), count: Palm.keypointCount)
        keypoints[0] = SIMD2(100, 150)
        let region = HandRegion(palm: Palm(low: SIMD2(80, 50), high: SIMD2(120, 150), keypoints: keypoints, score: 1))
        XCTAssertEqual(region.rotation, 90 - 14 * 2 * .pi - .pi / 2, accuracy: 1e-9)
    }

    func testSameHandSeenTwiceIsKeptOnce() {
        let hand = Landmarks(points: uprightHand.map { $0 / 1000 }, score: 1, rightHandScore: 1)
        var near = hand
        near.points = near.points.map { $0 + 0.01 }
        var far = hand
        far.points = far.points.map { $0 + 0.4 }
        XCTAssertEqual(HandDuplicates.removed(from: [hand, near, far], pictureSize: SIMD2(1000, 1000)), [hand, far])
    }

    func testInstalledModelsRunAndFindNoHandInABlackPicture() throws {
        try XCTSkipUnless(HandModelStore.isInstalled, "the hand models are not downloaded on this Mac")
        var picture: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 360, kCVPixelFormatType_32BGRA, nil, &picture)
        let black = try XCTUnwrap(picture)
        CVPixelBufferLockBaseAddress(black, [])
        memset(CVPixelBufferGetBaseAddress(black), 0, CVPixelBufferGetDataSize(black))
        CVPixelBufferUnlockBaseAddress(black, [])
        XCTAssertEqual(try HandLandmarker().hands(in: black, time: 0), [])
    }
}
