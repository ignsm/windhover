import simd
import XCTest
@testable import Windhover

final class KeysAndTiltTests: XCTestCase {
    func testMediaKeyEventsAreDecoded() {
        XCTAssertEqual(MediaKeys.key(data1: 0 << 16 | 0xA00)?.key, .volumeUp)
        XCTAssertEqual(MediaKeys.key(data1: 1 << 16 | 0xA00)?.key, .volumeDown)
        XCTAssertEqual(MediaKeys.key(data1: 7 << 16 | 0xA00)?.key, .mute)
        XCTAssertEqual(MediaKeys.key(data1: 2 << 16 | 0xA01)?.key, .brightnessUp)
        XCTAssertEqual(MediaKeys.key(data1: 3 << 16 | 0xB00)?.isDown, false)
        XCTAssertEqual(MediaKeys.key(data1: 3 << 16 | 0xA00)?.isDown, true)
        XCTAssertNil(MediaKeys.key(data1: 16 << 16 | 0xA00))
        XCTAssertNil(MediaKeys.key(data1: 0 << 16 | 0x100))
    }

    func testTiltTurnsThePictureClockwiseAroundTheCentre() {
        let centre = SIMD2(960.0, 600.0)
        let plain = ScreenMapping()
        let tilted = plain.tilted(by: radians(90), around: centre)
        let kept = tilted.texel(at: centre)
        XCTAssertEqual(kept.x, centre.x, accuracy: 1e-9)
        XCTAssertEqual(kept.y, centre.y, accuracy: 1e-9)
        let below = tilted.texel(at: centre + SIMD2(0, 100))
        XCTAssertEqual(below.x, centre.x + 100, accuracy: 1e-9)
        XCTAssertEqual(below.y, centre.y, accuracy: 1e-9)
        XCTAssertEqual(plain.tilted(by: 0, around: centre).matrix, plain.matrix)
    }

    func testCaptureIsStalledOnlyWhenAMovingPointerBringsNoFrames() {
        var watch = PointerWatch()
        XCTAssertNil(watch.movingSince(pointer: CGPoint(x: 1, y: 1), on: 7, now: 10))
        XCTAssertEqual(watch.movingSince(pointer: CGPoint(x: 2, y: 1), on: 7, now: 10.2), 10.2)
        XCTAssertEqual(watch.movingSince(pointer: CGPoint(x: 3, y: 1), on: 7, now: 11.4), 10.2)
        XCTAssertFalse(watch.isStalled(lastFrame: 3, movingSince: 10.2, now: 10.9))
        XCTAssertFalse(watch.isStalled(lastFrame: 11.3, movingSince: 10.2, now: 11.4))
        XCTAssertTrue(watch.isStalled(lastFrame: 3, movingSince: 10.2, now: 11.4))
        watch.restarted(at: 11.4)
        XCTAssertFalse(watch.isStalled(lastFrame: 3, movingSince: 12, now: 14))
        XCTAssertNil(watch.movingSince(pointer: CGPoint(x: 3, y: 1), on: 7, now: 20))
    }

    func testCrossingToAnotherDisplayStartsTheCountAgain() {
        var watch = PointerWatch()
        _ = watch.movingSince(pointer: CGPoint(x: 1, y: 1), on: 7, now: 10)
        XCTAssertEqual(watch.movingSince(pointer: CGPoint(x: 2, y: 1), on: 7, now: 10.2), 10.2)
        XCTAssertNil(watch.movingSince(pointer: CGPoint(x: 3, y: 1), on: 8, now: 11.6))
        XCTAssertEqual(watch.movingSince(pointer: CGPoint(x: 4, y: 1), on: 8, now: 11.8), 11.8)
    }

    func testRestartsThatBringNoFramesStopAfterAFewAttempts() {
        var watch = PointerWatch()
        var now = 100.0
        for _ in 0..<PointerWatch.attempts {
            XCTAssertTrue(watch.isStalled(lastFrame: 3, movingSince: now - 2, now: now))
            watch.restarted(at: now)
            now += 10
        }
        XCTAssertFalse(watch.isStalled(lastFrame: 3, movingSince: now - 2, now: now))
        XCTAssertFalse(watch.isStalled(lastFrame: now - 1, movingSince: now - 2, now: now))
        XCTAssertTrue(watch.isStalled(lastFrame: now - 1, movingSince: now + 8, now: now + 10))
    }

    func testForgettingMovementKeepsThePauseAfterARestart() {
        var watch = PointerWatch()
        watch.restarted(at: 50)
        watch.forgetMovement()
        XCTAssertFalse(watch.isStalled(lastFrame: 3, movingSince: 51, now: 53))
    }

    func testRepeatFlagOfAMediaKeyIsRead() {
        XCTAssertEqual(MediaKeys.key(data1: 7 << 16 | 0xA01)?.isRepeat, true)
        XCTAssertEqual(MediaKeys.key(data1: 7 << 16 | 0xA00)?.isRepeat, false)
    }
}
