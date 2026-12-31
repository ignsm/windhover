import XCTest
@testable import Windhover

final class RoomTests: XCTestCase {
    func testRoomAppearsAfterTheChosenShareIsOutOfView() {
        XCTAssertEqual(SceneGeometry.roomOpacity(visibleShare: 0.7, threshold: 0.35), 0)
        XCTAssertEqual(SceneGeometry.roomOpacity(visibleShare: 0.65, threshold: 0.35), 0, accuracy: 1e-9)
        XCTAssertEqual(SceneGeometry.roomOpacity(visibleShare: 0.5, threshold: 0.35), 1, accuracy: 1e-9)
        XCTAssertGreaterThan(SceneGeometry.roomOpacity(visibleShare: 0.7, threshold: 0.2), 0.2)
        XCTAssertEqual(SceneGeometry.roomOpacity(visibleShare: 0.5, threshold: 0.6), 0)
    }

    func testRoomStillAppearsFullyWhenTheScreenComesAlong() {
        var settings = Settings()
        settings.roomAfterHiddenShare = 0.65
        settings.keepInView = false
        XCTAssertEqual(settings.roomThreshold, 0.65)
        settings.keepInView = true
        XCTAssertEqual(SceneGeometry.roomOpacity(visibleShare: SceneGeometry.leashVisibleShare,
                                                 threshold: settings.roomThreshold), 1, accuracy: 1e-9)
    }

    func testShrunkPictureIsSharpenedAndFullSizeIsLeftAlone() {
        var settings = Settings()
        settings.sharpness = 0
        XCTAssertEqual(settings.sharpness(texelsPerPixel: 1), 0)
        XCTAssertEqual(settings.sharpness(texelsPerPixel: 2.2), Settings.sharpnessWhenShrunk)
        settings.sharpness = 0.9
        XCTAssertEqual(settings.sharpness(texelsPerPixel: 2.2), 0.9)
        XCTAssertEqual(settings.sharpness(texelsPerPixel: 0.5), 0.9)
    }
}
