import simd
import XCTest
@testable import Windhover

final class HandGestureTests: XCTestCase {
    private func hand(at centre: SIMD2<Double>, pinched: Bool, size: Double = 0.16) -> Hand {
        let wrist = centre + SIMD2(0, size / 2)
        let knuckle = centre - SIMD2(0, size / 2)
        func finger(_ offset: Double, curl: Double) -> [SIMD2<Double>] {
            (0..<4).map { knuckle + SIMD2(offset * size, -Double($0) * size * 0.3 * curl) }
        }
        var fingers = [finger(-0.9, curl: 1), finger(-0.2, curl: 1), finger(0, curl: 1), finger(0.2, curl: 1),
                       finger(0.4, curl: 1)]
        if pinched { fingers[0][3] = fingers[1][3] + SIMD2(0.01, 0) }
        return Hand(wrist: wrist, fingers: fingers)
    }

    private func run(_ gestures: inout HandGestures, _ frames: [[Hand]], from start: Double = 0) -> [HandGestures.Event] {
        frames.enumerated().flatMap { gestures.update(hands: $1, time: start + Double($0) / 30) }
    }

    func testPinchAtTheLeftEdgeMovesBrightnessByTravel() {
        var gestures = HandGestures()
        let up = (0..<9).map { [hand(at: SIMD2(0.2, 0.4 - Double(max($0 - 2, 0)) * 0.02), pinched: true)] }
        let events = run(&gestures, up)
        XCTAssertEqual(events.first, .levelBegan(.brightness))
        let steps = events.reduce(0) { total, event in
            if case .levelStep(.brightness, let count) = event { return total + count }
            return total
        }
        XCTAssertEqual(steps, 2)
        let released = run(&gestures, Array(repeating: [hand(at: SIMD2(0.2, 0.3), pinched: false)], count: 12), from: 1)
        XCTAssertEqual(released, [.levelEnded])
    }

    func testPinchAtTheRightEdgeIsVolumeAndDownLowersIt() {
        var gestures = HandGestures()
        let down = (0..<8).map { [hand(at: SIMD2(0.8, 0.2 + Double($0) * 0.03), pinched: true)] }
        let events = run(&gestures, down)
        XCTAssertEqual(events.first, .levelBegan(.volume))
        XCTAssertTrue(events.contains(.levelStep(.volume, -1)))
    }

    func testSmallHandsDoNothing() {
        var gestures = HandGestures()
        let far = hand(at: SIMD2(0.2, 0.3), pinched: true, size: 0.04)
        XCTAssertEqual(run(&gestures, Array(repeating: [far], count: 6), from: 1), [])
    }

    func testOneNoisyFrameDoesNotStartAGesture() {
        var gestures = HandGestures()
        let frames = [[hand(at: SIMD2(0.2, 0.3), pinched: true)], [hand(at: SIMD2(0.2, 0.3), pinched: false)],
                      [hand(at: SIMD2(0.2, 0.3), pinched: true)], [hand(at: SIMD2(0.2, 0.3), pinched: false)]]
        XCTAssertEqual(run(&gestures, frames), [])
    }

    func testTwoPinchedHandsPulledApartGrowTheScreen() {
        var gestures = HandGestures()
        let frames = (0..<8).map { index -> [Hand] in
            let spread = 0.1 + Double(max(index - 2, 0)) * 0.02
            return [hand(at: SIMD2(0.5 - spread, 0.3), pinched: true), hand(at: SIMD2(0.5 + spread, 0.3), pinched: true)]
        }
        let events = run(&gestures, frames)
        XCTAssertEqual(events.first, .resizeBegan)
        guard case .resize(let scale, let turn)? = events.last else { return XCTFail("no resize") }
        XCTAssertEqual(turn, 0, accuracy: 0.001)
        XCTAssertEqual(scale, 0.4 / 0.2, accuracy: 0.05)
    }

    func testOpenHandWaveSwitchesScreenOnce() {
        var gestures = HandGestures()
        let wave = (0..<10).map { [hand(at: SIMD2(0.75 - Double($0) * 0.05, 0.3), pinched: false)] }
        XCTAssertEqual(run(&gestures, wave), [.swipe(-1)])
        let slow = (0..<40).map { [hand(at: SIMD2(0.75 - Double($0) * 0.005, 0.3), pinched: false)] }
        XCTAssertEqual(run(&gestures, slow, from: 5), [])
    }

    func testTurningTheHeadNeitherWavesNorMovesALevel() {
        var gestures = HandGestures()
        let wave = (0..<10).map { [hand(at: SIMD2(0.75 - Double($0) * 0.05, 0.3), pinched: false)] }
        let waved = wave.enumerated().flatMap { gestures.update(hands: $1, time: Double($0) / 30, headIsTurning: true) }
        XCTAssertEqual(waved, [])
        var level = HandGestures()
        let drag = (0..<12).map { [hand(at: SIMD2(0.2, 0.5 - Double($0) * 0.03), pinched: true)] }
        let moved = drag.enumerated().flatMap { level.update(hands: $1, time: Double($0) / 30, headIsTurning: $0 > 2) }
        XCTAssertEqual(moved, [.levelBegan(.brightness)])
    }

    func testAfterResizeTheRemainingHandDoesNotStartALevel() {
        var gestures = HandGestures()
        let both = [hand(at: SIMD2(0.2, 0.3), pinched: true), hand(at: SIMD2(0.8, 0.3), pinched: true)]
        XCTAssertEqual(run(&gestures, Array(repeating: both, count: 4)).first, .resizeBegan)
        let one = (0..<20).map { [hand(at: SIMD2(0.2, 0.3 + Double($0) * 0.02), pinched: true)] }
        XCTAssertEqual(run(&gestures, one, from: 1), [.resizeEnded])
        let released = Array(repeating: [hand(at: SIMD2(0.2, 0.3), pinched: false)], count: 2)
        XCTAssertEqual(run(&gestures, released, from: 2), [])
        let again = Array(repeating: [hand(at: SIMD2(0.2, 0.3), pinched: true)], count: 4)
        XCTAssertEqual(run(&gestures, again, from: 3), [.levelBegan(.brightness)])
    }

    func testSecondRelaxedHandDoesNotTurnALevelIntoResize() {
        var gestures = HandGestures()
        XCTAssertEqual(run(&gestures, Array(repeating: [hand(at: SIMD2(0.2, 0.3), pinched: true)], count: 4)),
                       [.levelBegan(.brightness)])
        let relaxed = hand(at: SIMD2(0.8, 0.3), pinched: false)
        let frames = Array(repeating: [hand(at: SIMD2(0.2, 0.3), pinched: true), relaxed], count: 6)
        XCTAssertEqual(run(&gestures, frames, from: 1), [])
    }

    func testFocusedNeighbourMovesEveryScreenAside() {
        var settings = Settings()
        settings.screenCount = 3
        XCTAssertEqual(settings.screenSlots, [0, 1, -1])
        var config = RenderConfig()
        config.focusSlot = 1
        XCTAssertEqual(settings.screenSlots.map { $0 - config.focusSlot }, [-1, 0, -2])
    }

    func testPinchInTheMiddleScrollsWithTheHand() {
        var gestures = HandGestures()
        let drag = (0..<8).map { [hand(at: SIMD2(0.5, 0.3 - Double(max($0 - 2, 0)) * 0.02), pinched: true)] }
        let events = run(&gestures, drag)
        XCTAssertEqual(events.first, .scrollBegan)
        let travel = events.reduce(0.0) { total, event in
            if case .scroll(let step) = event { return total + step.y }
            return total
        }
        XCTAssertEqual(travel, -0.1, accuracy: 0.001)
    }

    func testWaveSurvivesBlurredFramesAndAHalfClosedHand() {
        var gestures = HandGestures()
        let frames: [[Hand]] = (0..<8).map { $0 % 3 == 1 ? [] : [hand(at: SIMD2(0.7 - Double($0) * 0.05, 0.3), pinched: false)] }
        XCTAssertEqual(run(&gestures, frames), [.swipe(-1)])
    }

    func testRaisingOneHandAndLoweringTheOtherTurnsTheScreen() {
        var gestures = HandGestures()
        let frames = (0..<8).map { index -> [Hand] in
            let lift = Double(max(index - 2, 0)) * 0.02
            return [hand(at: SIMD2(0.4, 0.3 + lift), pinched: true), hand(at: SIMD2(0.6, 0.3 - lift), pinched: true)]
        }
        guard case .resize(_, let turn)? = run(&gestures, frames).last else { return XCTFail("no resize") }
        XCTAssertEqual(turn, -atan2(0.2, 0.2), accuracy: 0.05)
    }

    func testPinchInTheMiddleDraggedSidewaysZoomsThePage() {
        var gestures = HandGestures()
        let drag = (0..<12).map { [hand(at: SIMD2(0.45 + Double(max($0 - 2, 0)) * 0.02, 0.3), pinched: true)] }
        let steps = run(&gestures, drag).reduce(0) { total, event in
            if case .pageZoom(let step) = event { return total + step }
            if case .scroll = event { XCTFail("scrolled") }
            return total
        }
        XCTAssertEqual(steps, 2)
    }

    func testShortWaveThatDipsCountsOnItsFirstStroke() {
        var gestures = HandGestures()
        let places: [SIMD2<Double>?] = [SIMD2(0.43, 0.38), SIMD2(0.46, 0.34), nil, SIMD2(0.5, 0.3), SIMD2(0.56, 0.28), nil, nil,
                                        SIMD2(0.42, 0.36), SIMD2(0.41, 0.36)]
        let frames = places.map { $0.map { [hand(at: $0, pinched: false, size: 0.1)] } ?? [] }
        XCTAssertEqual(run(&gestures, frames), [.swipe(1)])
    }
}
