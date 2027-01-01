import simd
import XCTest
@testable import Windhover

final class PalmDetectionTests: XCTestCase {
    private func palm(at low: SIMD2<Double>, side: Double = 0.2, score: Double) -> Palm {
        Palm(low: low, high: low + side, keypoints: Array(repeating: low, count: Palm.keypointCount), score: score)
    }

    func testAnchorsCoverBothGridsInTheOrderOfTheModel() {
        let anchors = PalmAnchors.centres(inputSide: 192)
        XCTAssertEqual(anchors.count, 2016)
        XCTAssertEqual(anchors[0], SIMD2(0.5, 0.5) / 24)
        XCTAssertEqual(anchors[1], anchors[0])
        XCTAssertEqual(anchors[2], SIMD2(1.5, 0.5) / 24)
        XCTAssertEqual(anchors[48], SIMD2(0.5, 1.5) / 24)
        XCTAssertEqual(anchors[1151], SIMD2(23.5, 23.5) / 24)
        XCTAssertEqual(anchors[1152], SIMD2(0.5, 0.5) / 12)
        XCTAssertEqual(anchors[1157], anchors[1152])
        XCTAssertEqual(anchors[1158], SIMD2(1.5, 0.5) / 12)
        XCTAssertEqual(anchors[2015], SIMD2(11.5, 11.5) / 12)
    }

    func testDecodingMovesTheBoxFromItsAnchorAndDropsWeakOnes() throws {
        let decoder = PalmDecoder(anchors: [SIMD2(0.5, 0.5), SIMD2(0.25, 0.75)], inputSide: 100, smallestScore: 0.4)
        let weak = [Float](repeating: 0, count: PalmDecoder.valuesPerBox)
        let strong: [Float] = [10, -5, 20, 40] + (0..<7).flatMap { [Float($0), Float(-$0)] }
        let palms = decoder.palms(boxes: weak + strong, logits: [-3, 2])
        XCTAssertEqual(palms.count, 1)
        let found = try XCTUnwrap(palms.first)
        XCTAssertEqual(simd_distance(found.low, SIMD2(0.25, 0.5)), 0, accuracy: 1e-9)
        XCTAssertEqual(simd_distance(found.high, SIMD2(0.45, 0.9)), 0, accuracy: 1e-9)
        XCTAssertEqual(simd_distance(found.middleKnuckle, SIMD2(0.27, 0.73)), 0, accuracy: 1e-9)
        XCTAssertEqual(found.score, 1 / (1 + exp(-2)), accuracy: 1e-9)
    }

    func testDecodingRejectsOutputOfTheWrongLength() {
        let decoder = PalmDecoder(anchors: [SIMD2(0.5, 0.5)], inputSide: 100, smallestScore: 0.4)
        XCTAssertEqual(decoder.palms(boxes: [1, 2], logits: [5]), [])
    }

    func testOverlappingPalmsBecomeOneWeightedByScore() throws {
        let merged = PalmSuppression.merged([palm(at: SIMD2(0.12, 0.1), score: 0.3), palm(at: SIMD2(0.1, 0.1), score: 0.9)])
        XCTAssertEqual(merged.count, 1)
        let found = try XCTUnwrap(merged.first)
        XCTAssertEqual(found.score, 0.9)
        XCTAssertEqual(found.low.x, 0.105, accuracy: 1e-9)
        XCTAssertEqual(found.high.x, 0.305, accuracy: 1e-9)
        XCTAssertEqual(found.wrist.x, 0.105, accuracy: 1e-9)
    }

    func testPalmsApartStayApartStrongestFirst() {
        let weak = palm(at: SIMD2(0.1, 0.1), score: 0.5)
        let strong = palm(at: SIMD2(0.6, 0.6), score: 0.8)
        let merged = PalmSuppression.merged([weak, strong])
        XCTAssertEqual(merged.map(\.score), [0.8, 0.5])
    }

    func testEmptyBoxDoesNotHangTheMerge() {
        XCTAssertEqual(PalmSuppression.merged([palm(at: SIMD2(0.1, 0.1), side: 0, score: 0.5)]).count, 1)
    }

    func testOverlapIsSharedAreaOverWholeArea() {
        let share = BoxOverlap.share(low: SIMD2(0, 0), high: SIMD2(2, 2), otherLow: SIMD2(1, 0), otherHigh: SIMD2(3, 2))
        XCTAssertEqual(share, 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(BoxOverlap.share(low: SIMD2(0, 0), high: SIMD2(1, 1), otherLow: SIMD2(1, 0), otherHigh: SIMD2(2, 1)), 0)
    }
}
