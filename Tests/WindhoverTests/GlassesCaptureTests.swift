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
        XCTAssertEqual(english.consume("glasses screenshot glasses record"), [.toggleRecording])
        var russian = VoiceCommandParser(language: .russian)
        XCTAssertEqual(russian.consume("очки скриншот очки запись"), [.screenshot, .toggleRecording])
        var stopping = VoiceCommandParser(language: .russian)
        XCTAssertEqual(stopping.consume("очки останови запись"), [.stopRecording])
        var starting = VoiceCommandParser(language: .english)
        XCTAssertEqual(starting.consume("glasses start the recording"), [.startRecording])
    }

    func testStopWaitsForTheRestOfThePhraseWhileSpeechIsStillComing() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("glasses stop", settled: false), [])
        XCTAssertEqual(parser.consume("glasses stop recording", settled: false), [.stopRecording])
        XCTAssertFalse(parser.isHolding)
        var plain = VoiceCommandParser(language: .english)
        XCTAssertEqual(plain.consume("glasses stop", settled: false), [])
        XCTAssertEqual(plain.consume("glasses stop"), [])
        XCTAssertEqual(plain.consume("glasses stop hide"), [])
        var other = VoiceCommandParser(language: .english)
        XCTAssertEqual(other.consume("glasses closer", settled: false), [.zoomIn])
        var wordy = VoiceCommandParser(language: .english)
        XCTAssertEqual(wordy.consume("glasses stop the", settled: false), [])
        XCTAssertFalse(wordy.isHolding)
        XCTAssertEqual(wordy.consume("glasses stop the recording", settled: false), [.stopRecording])
        var russian = VoiceCommandParser(language: .russian)
        XCTAssertEqual(russian.consume("очки останови эту", settled: false), [])
        XCTAssertEqual(russian.consume("очки останови эту запись", settled: false), [.stopRecording])
    }

    func testMentioningVideoDoesNotOverrideAnotherCommand() {
        var zoom = VoiceCommandParser(language: .english)
        XCTAssertEqual(zoom.consume("glasses zoom in on the video"), [.zoomIn])
        var bigger = VoiceCommandParser(language: .english)
        XCTAssertEqual(bigger.consume("glasses make the video bigger"), [.zoomIn])
        var shot = VoiceCommandParser(language: .english)
        XCTAssertEqual(shot.consume("glasses screenshot of the video"), [.screenshot])
        var bare = VoiceCommandParser(language: .english)
        XCTAssertEqual(bare.consume("glasses video"), [.toggleRecording])
    }

    func testSecondFileInTheSameSecondGetsItsOwnName() throws {
        let date = Date(timeIntervalSince1970: 0)
        let first = CaptureFolder.freeFile(in: folder, fileExtension: "png", at: date)
        try Data([1]).write(to: first)
        let second = CaptureFolder.freeFile(in: folder, fileExtension: "png", at: date)
        XCTAssertNotEqual(first, second)
        XCTAssertTrue(second.lastPathComponent.hasSuffix(" 2.png"))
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
        for tick in 0..<48 {
            Thread.sleep(forTimeInterval: 1.0 / 120)
            guard let target = recorder.target(width: 640, height: 400, now: 10 + Double(tick) / 120) else { continue }
            recorder.finish(target)
            written += 1
        }
        XCTAssertEqual(written, 24)
        recorder.stopRecording()
        recorder.waitUntilSaved(seconds: 10)
        XCTAssertFalse(recorder.isRecording)
        wait(for: [saved], timeout: 10)
        let file = try XCTUnwrap(url)
        XCTAssertGreaterThan(try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0, 1000)
        let length = expectation(description: "length")
        Task {
            let seconds = try await AVURLAsset(url: file).load(.duration).seconds
            XCTAssertEqual(seconds, 0.4, accuracy: 0.05)
            length.fulfill()
        }
        wait(for: [length], timeout: 5)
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

    func testVideoWithSoundHasASoundTrack() throws {
        let url = folder.appendingPathComponent("sound.mov")
        let movie = try MovieFile(url: url, width: 640, height: 400, soundChannels: 1)
        var picture: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 400, kCVPixelFormatType_32BGRA, nil, &picture)
        let frame = try XCTUnwrap(picture)
        for tick in 0..<12 {
            let time = 5 + Double(tick) / 60
            movie.append(frame, at: time)
            movie.append(sound: try tone(at: time, seconds: 1.0 / 60))
            Thread.sleep(forTimeInterval: 1.0 / 60)
        }
        let closed = expectation(description: "closed")
        movie.close { error in
            XCTAssertNil(error)
            closed.fulfill()
        }
        wait(for: [closed], timeout: 10)
        let counted = expectation(description: "counted")
        Task {
            let tracks = try await AVURLAsset(url: url).load(.tracks)
            XCTAssertEqual(tracks.filter { $0.mediaType == .audio }.count, 1)
            XCTAssertEqual(tracks.filter { $0.mediaType == .video }.count, 1)
            counted.fulfill()
        }
        wait(for: [counted], timeout: 5)
    }

    private func tone(at seconds: Double, seconds length: Double) throws -> CMSampleBuffer {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
        let count = AVAudioFrameCount(48000 * length)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
        buffer.frameLength = count
        for index in 0..<Int(count) { buffer.floatChannelData?[0][index] = sin(Float(index) * 0.06) * 0.3 }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48000),
                                        presentationTimeStamp: CMTime(seconds: seconds, preferredTimescale: 48000),
                                        decodeTimeStamp: .invalid)
        var samples: CMSampleBuffer?
        CMSampleBufferCreate(allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil,
                             formatDescription: format.formatDescription, sampleCount: CMItemCount(count),
                             sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 0,
                             sampleSizeArray: nil, sampleBufferOut: &samples)
        let made = try XCTUnwrap(samples)
        CMSampleBufferSetDataBufferFromAudioBufferList(made, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil,
                                                       flags: 0, bufferList: buffer.audioBufferList)
        return made
    }

    func testStopCaptureEndsTheVideoAndKeepsTheScreen() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("glasses stop capture"), [.stopRecording])
        var filming = VoiceCommandParser(language: .russian)
        XCTAssertEqual(filming.consume("очки останови съёмку"), [.stopRecording])
    }
}
