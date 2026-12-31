import AVFoundation
import Metal
import XCTest
@testable import Windhover

final class GlassesCaptureTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("windhover-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func testSpokenCaptureCommands() {
        var english = VoiceCommandParser(language: .english)
        XCTAssertEqual(english.consume("glasses screenshot"), [.screenshot])
        XCTAssertEqual(english.consume("glasses screenshot glasses stop recording"), [.toggleRecording])
        var plain = VoiceCommandParser(language: .english)
        XCTAssertEqual(plain.consume("glasses stop"), [.stop])
        var russian = VoiceCommandParser(language: .russian)
        XCTAssertEqual(russian.consume("очки скриншот очки запись"), [.screenshot, .toggleRecording])
    }

    func testFileNameCarriesTheTime() {
        let date = Date(timeIntervalSince1970: 0)
        let name = CaptureFolder.name(at: date, fileExtension: "png")
        XCTAssertTrue(name.hasPrefix("Windhover 19"))
        XCTAssertTrue(name.hasSuffix(".png"))
        XCTAssertFalse(name.contains(":"))
    }

    func testStillIsSavedWithThePictureThatWasDrawn() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let recorder = try XCTUnwrap(FrameRecorder(device: device, folder: folder))
        XCTAssertNil(recorder.target(width: 64, height: 40, now: 1))
        let saved = expectation(description: "saved")
        var url: URL?
        recorder.onResult = {
            if case .success(.still(let file)) = $0 { url = file }
            saved.fulfill()
        }
        recorder.takeStill()
        let target = try XCTUnwrap(recorder.target(width: 64, height: 40, now: 1))
        XCTAssertNil(recorder.target(width: 64, height: 40, now: 1.1))
        var pixels = [UInt8](repeating: 0, count: 64 * 40 * 4)
        for index in 0..<64 * 40 { pixels.replaceSubrange(index * 4..<index * 4 + 4, with: [0, 0, 255, 255]) }
        target.texture.replace(region: MTLRegionMake2D(0, 0, 64, 40), mipmapLevel: 0, withBytes: pixels,
                               bytesPerRow: 64 * 4)
        recorder.finish(target)
        wait(for: [saved], timeout: 5)
        let image = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: XCTUnwrap(url))))
        XCTAssertEqual(image.pixelsWide, 64)
        XCTAssertEqual(image.pixelsHigh, 40)
        let colour = try XCTUnwrap(image.colorAt(x: 10, y: 10))
        XCTAssertGreaterThan(colour.redComponent, 0.9)
        XCTAssertLessThan(colour.blueComponent, 0.1)
    }

    func testVideoKeepsSixtyFramesASecondFromAFasterDisplay() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let recorder = try XCTUnwrap(FrameRecorder(device: device, folder: folder))
        let saved = expectation(description: "saved")
        var url: URL?
        recorder.onResult = {
            if case .success(.movie(let file)) = $0 { url = file }
            saved.fulfill()
        }
        try recorder.startRecording(width: 640, height: 400)
        XCTAssertTrue(recorder.isRecording)
        var written = 0
        for tick in 0..<120 {
            guard let target = recorder.target(width: 640, height: 400, now: 10 + Double(tick) / 120) else { continue }
            recorder.finish(target)
            written += 1
        }
        XCTAssertEqual(written, 60)
        recorder.stopRecording()
        XCTAssertFalse(recorder.isRecording)
        wait(for: [saved], timeout: 10)
        let size = try XCTUnwrap(url).resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        XCTAssertGreaterThan(size, 1000)
    }

    func testStoppingWithoutFramesReportsThatNothingWasRecorded() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let recorder = try XCTUnwrap(FrameRecorder(device: device, folder: folder))
        let done = expectation(description: "done")
        var failed = false
        recorder.onResult = {
            if case .failure = $0 { failed = true }
            done.fulfill()
        }
        try recorder.startRecording(width: 640, height: 400)
        recorder.stopRecording()
        wait(for: [done], timeout: 5)
        XCTAssertTrue(failed)
    }
}
