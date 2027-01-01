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

    private func still(_ place: SIMD2<Double>, pinched: Bool, frames: Int) -> [[Hand]] {
        Array(repeating: [hand(at: place, pinched: pinched)], count: frames)
    }

    func testShortPinchIsATapWhereItBegan() {
        var gestures = HandGestures()
        let place = SIMD2(0.5, 0.3)
        let pinched = hand(at: place, pinched: true)
        let events = run(&gestures, still(place, pinched: true, frames: 4) + still(place, pinched: false, frames: 3))
        XCTAssertEqual(events, [.tap(pinched.pinchPoint)])
    }

    func testPinchThatMovesStraightAwayScrollsWithTheHand() {
        var gestures = HandGestures()
        let drag = (0..<8).map { [hand(at: SIMD2(0.5 + Double($0) * 0.01, 0.3 - Double($0) * 0.02), pinched: true)] }
        let events = run(&gestures, drag + still(SIMD2(0.57, 0.16), pinched: false, frames: 3))
        guard case .scrollBegan(let start)? = events.first else { return XCTFail("no scroll") }
        XCTAssertEqual(events.last, .scrollEnded)
        var place = start
        for case .scroll(let from, let to) in events {
            XCTAssertEqual(from, place)
            place = to
        }
        XCTAssertEqual(place.y - start.y, -0.12, accuracy: 0.001)
        XCTAssertEqual(place.x - start.x, 0.06, accuracy: 0.001)
    }

    func testPinchHeldStillBecomesADrag() {
        var gestures = HandGestures()
        let move = (0..<5).map { [hand(at: SIMD2(0.5 + Double($0) * 0.02, 0.3), pinched: true)] }
        let events = run(&gestures, still(SIMD2(0.5, 0.3), pinched: true, frames: 28) + move
            + still(SIMD2(0.58, 0.3), pinched: false, frames: 3))
        guard case .dragBegan? = events.first, case .drag(let last)? = events.dropLast().last else {
            return XCTFail("no drag: \(events)")
        }
        XCTAssertEqual(last, hand(at: SIMD2(0.58, 0.3), pinched: true).pinchPoint)
        XCTAssertEqual(events.last, .dragEnded)
        XCTAssertFalse(events.contains { if case .tap = $0 { true } else { false } })
    }

    func testAPinchThatVanishesIsNotAClick() {
        var gestures = HandGestures()
        let frames = still(SIMD2(0.5, 0.3), pinched: true, frames: 4) + Array(repeating: [], count: 12)
        XCTAssertEqual(run(&gestures, frames), [])
    }

    func testSmallHandsAndOneNoisyFrameDoNothing() {
        var gestures = HandGestures()
        let far = hand(at: SIMD2(0.5, 0.3), pinched: true, size: 0.04)
        XCTAssertEqual(run(&gestures, Array(repeating: [far], count: 6)), [])
        let noisy = still(SIMD2(0.5, 0.3), pinched: false, frames: 2) + still(SIMD2(0.5, 0.3), pinched: true, frames: 1)
            + still(SIMD2(0.5, 0.3), pinched: false, frames: 3)
        XCTAssertEqual(run(&gestures, noisy, from: 1), [])
    }

    func testTurningTheHeadDoesNotWave() {
        var gestures = HandGestures()
        let wave = (0..<10).map { [hand(at: SIMD2(0.75 - Double($0) * 0.05, 0.3), pinched: false)] }
        let waved = wave.enumerated().flatMap { gestures.update(hands: $1, time: Double($0) / 30, headIsTurning: true) }
        XCTAssertEqual(waved, [])
    }

    func testAfterZoomTheRemainingHandDoesNotClickOrScroll() {
        var gestures = HandGestures()
        let both = [hand(at: SIMD2(0.2, 0.3), pinched: true), hand(at: SIMD2(0.8, 0.3), pinched: true)]
        guard case .zoomBegan? = run(&gestures, Array(repeating: both, count: 4)).first else { return XCTFail("no zoom") }
        let one = (0..<20).map { [hand(at: SIMD2(0.2, 0.3 + Double($0) * 0.02), pinched: true)] }
        XCTAssertEqual(run(&gestures, one, from: 1), [.zoomEnded])
    }

    func testPinchPointMapsToTheDesktopUnderIt() {
        let display = CGMainDisplayID()
        let bounds = CGDisplayBounds(display)
        var map = PointerMap(displaySize: SIMD2(1920, 1200))
        map.screens = [PointerMap.Screen(mapping: ScreenMapping(), textureSize: SIMD2(1920, 1200), displayID: display)]
        XCTAssertEqual(map.pixel(camera: SIMD2(0.5, 0.5), heightShare: 0.75), SIMD2(960, 600))
        XCTAssertEqual(map.pixel(camera: SIMD2(0.25, 0.5), heightShare: 0.625).x, 480, accuracy: 0.001)
        guard let point = map.desktopPoint(camera: SIMD2(0.25, 0.75), heightShare: 0.625) else { return XCTFail("off screen") }
        XCTAssertEqual(point.x, bounds.minX + bounds.width * 0.25, accuracy: 0.5)
        XCTAssertEqual(point.y, bounds.minY + bounds.height * 0.75, accuracy: 0.5)
        XCTAssertNil(map.desktopPoint(camera: SIMD2(1.2, 0.5), heightShare: 0.625))
    }

    func testTwoPinchedHandsPulledApartZoomWhatIsBetweenThem() {
        var gestures = HandGestures()
        let frames = (0..<8).map { index -> [Hand] in
            let spread = 0.1 + Double(max(index - 2, 0)) * 0.02
            return [hand(at: SIMD2(0.5 - spread, 0.3), pinched: true), hand(at: SIMD2(0.5 + spread, 0.3), pinched: true)]
        }
        let events = run(&gestures, frames)
        guard case .zoomBegan(let centre)? = events.first else { return XCTFail("no zoom") }
        XCTAssertEqual(centre.x, 0.5, accuracy: 0.05)
        guard case .zoom(let scale)? = events.last else { return XCTFail("no zoom") }
        XCTAssertEqual(scale, 0.4 / 0.2, accuracy: 0.05)
    }

    func testOpenHandWaveSwitchesScreenOnce() {
        var gestures = HandGestures()
        let wave = (0..<10).map { [hand(at: SIMD2(0.75 - Double($0) * 0.05, 0.3), pinched: false)] }
        XCTAssertEqual(run(&gestures, wave), [.swipe(-1)])
        let slow = (0..<40).map { [hand(at: SIMD2(0.75 - Double($0) * 0.005, 0.3), pinched: false)] }
        XCTAssertEqual(run(&gestures, slow, from: 5), [])
    }

    func testWaveSurvivesBlurredFramesAndAHalfClosedHand() {
        var gestures = HandGestures()
        let frames: [[Hand]] = (0..<8).map { $0 % 3 == 1 ? [] : [hand(at: SIMD2(0.7 - Double($0) * 0.05, 0.3), pinched: false)] }
        XCTAssertEqual(run(&gestures, frames), [.swipe(-1)])
    }

    func testAShortOrWobblyHandMoveIsNotAWave() {
        var gestures = HandGestures()
        let short = (0..<6).map { [hand(at: SIMD2(0.43 + Double($0) * 0.025, 0.3), pinched: false)] }
        XCTAssertEqual(run(&gestures, short), [])
        let wobbly = [0.3, 0.38, 0.33, 0.42, 0.36, 0.47, 0.41, 0.52].map { [hand(at: SIMD2($0, 0.3), pinched: false)] }
        XCTAssertEqual(run(&gestures, wobbly, from: 3), [])
    }

    func testAClickLandsWhereTheHandAimedBeforeTheFingersClosed() {
        var gestures = HandGestures()
        let aimed = hand(at: SIMD2(0.5, 0.3), pinched: false, size: 0.12)
        let closed = hand(at: SIMD2(0.5, 0.3), pinched: true, size: 0.12)
        XCTAssertGreaterThan(simd_distance(aimed.pinchPoint, closed.pinchPoint), 0.03)
        let frames = Array(repeating: [aimed], count: 6) + Array(repeating: [closed], count: 4)
            + Array(repeating: [aimed], count: 3)
        guard case .tap(let place)? = run(&gestures, frames).last else { return XCTFail("no click") }
        XCTAssertEqual(simd_distance(place, aimed.pinchPoint), 0, accuracy: 0.001)
    }

    func testAPinchSeenOnAFastMovingHandIsIgnored() {
        var gestures = HandGestures()
        let rushing = (0..<6).map { [hand(at: SIMD2(0.5, 0.1 + Double($0) * 0.04), pinched: false)] }
        let frames = rushing + still(SIMD2(0.5, 0.34), pinched: true, frames: 4) + still(SIMD2(0.5, 0.34), pinched: false, frames: 3)
        XCTAssertEqual(run(&gestures, frames), [])
    }

    func testAPinchOnAHandThatFliesAwayIsNotAClick() {
        var gestures = HandGestures()
        let frames = still(SIMD2(0.5, 0.35), pinched: true, frames: 4) + [0.3, 0.22, 0.16].map { [hand(at: SIMD2(0.5, $0), pinched: false)] }
        XCTAssertEqual(run(&gestures, frames), [])
    }

    func testOneFlickeringFrameDoesNotEndAPinch() {
        var gestures = HandGestures()
        let place = SIMD2(0.5, 0.3)
        let frames = still(place, pinched: true, frames: 4) + still(place, pinched: false, frames: 1)
            + still(place, pinched: true, frames: 3) + still(place, pinched: false, frames: 3)
        XCTAssertEqual(run(&gestures, frames).count, 1)
    }

    func testFocusedNeighbourMovesEveryScreenAside() {
        var settings = Settings()
        settings.screenCount = 3
        XCTAssertEqual(settings.screenSlots, [0, 1, -1])
        var config = RenderConfig()
        config.focusSlot = 1
        XCTAssertEqual(settings.screenSlots.map { $0 - config.focusSlot }, [-1, 0, -2])
    }
}
