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
        XCTAssertNil(watch.movingSince(pointer: CGPoint(x: 1, y: 1), now: 10))
        let since = watch.movingSince(pointer: CGPoint(x: 2, y: 1), now: 10.2)
        XCTAssertEqual(since, 10.2)
        XCTAssertEqual(watch.movingSince(pointer: CGPoint(x: 3, y: 1), now: 11.4), 10.2)
        XCTAssertFalse(watch.isStalled(lastFrame: 3, movingSince: 10.2, now: 10.9))
        XCTAssertFalse(watch.isStalled(lastFrame: 11.3, movingSince: 10.2, now: 11.4))
        XCTAssertTrue(watch.isStalled(lastFrame: 3, movingSince: 10.2, now: 11.4))
        watch.restarted(at: 11.4)
        XCTAssertFalse(watch.isStalled(lastFrame: 3, movingSince: 12, now: 14))
        XCTAssertNil(watch.movingSince(pointer: CGPoint(x: 3, y: 1), now: 20))
    }
}
