import simd
import XCTest
@testable import LumaAnchor

final class VoiceCommandParserTests: XCTestCase {
    func testCommandAfterTheTranscriptStartsOverIsHeard() {
        var parser = VoiceCommandParser(language: .russian)
        XCTAssertEqual(parser.consume("люма центр"), [.recentre])
        XCTAssertEqual(parser.consume("люма центр"), [])
        // After a pause the recogniser begins a new transcript without the earlier words.
        XCTAssertEqual(parser.consume("люма"), [])
        XCTAssertEqual(parser.consume("люма ближе"), [.zoomIn])
    }

    func testCommandNeedsTheWakeWord() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("please stop the meeting and zoom in"), [])
        XCTAssertEqual(parser.consume("please stop the meeting and zoom in luma center"), [.recentre])
    }

    func testGrowingTranscriptFiresEachCommandOnce() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("Luma"), [])
        XCTAssertEqual(parser.consume("Luma zoom"), [])
        XCTAssertEqual(parser.consume("Luma zoom out"), [.zoomOut])
        XCTAssertEqual(parser.consume("Luma zoom out a bit"), [])
        XCTAssertEqual(parser.consume("Luma zoom out a bit Luma closer"), [.zoomIn])
        parser.reset()
        XCTAssertEqual(parser.consume("Luma closer"), [.zoomIn])
    }

    func testZoomInAndZoomOutAreToldApart() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("luma zoom in luma zoom out luma farther luma bigger"),
                       [.zoomIn, .zoomOut, .zoomOut, .zoomIn])
    }

    func testCommandFarFromTheWakeWordIsIgnored() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("luma is the name of the glasses that I bought last week so stop"), [])
    }

    func testRussianPhrases() {
        var parser = VoiceCommandParser(language: .russian)
        XCTAssertEqual(parser.consume("Люма, по центру"), [.recentre])
        XCTAssertEqual(parser.consume("Люма, по центру. Люма дальше"), [.zoomOut])
        XCTAssertEqual(parser.consume("Люма, по центру. Люма дальше люма ближе люма стабилизацию люма стоп"),
                       [.zoomIn, .toggleStabilization, .stop])
    }

    func testEveryCommandHasAnExampleInBothLanguages() {
        for language in VoiceLanguage.allCases {
            XCTAssertEqual(Set(language.examples.map(\.command)), Set(VoiceCommand.allCases))
            for example in language.examples {
                var parser = VoiceCommandParser(language: language)
                XCTAssertEqual(parser.consume(example.phrase), [example.command], example.phrase)
            }
        }
    }
}

final class CalibratorTests: XCTestCase {
    private func sway(amplitudeDegrees: Double, count: Int = 500) -> [simd_quatd] {
        (0..<count).map { simd_quatd(yaw: radians(amplitudeDegrees * sin(Double($0) * 0.05)), pitch: 0) }
    }

    func testSummaryReportsTremorSpeedAndSway() throws {
        let speeds = (0..<500).map { 0.5 + Double($0 % 100) / 100 }
        let measurement = try XCTUnwrap(Calibrator.summarize(speeds: speeds, orientations: sway(amplitudeDegrees: 0.1)))
        XCTAssertEqual(measurement.typicalSpeed, 1.45, accuracy: 0.02)
        XCTAssertEqual(measurement.wander, 0.1, accuracy: 0.01)
    }

    func testTooFewSamplesGiveNoResult() {
        XCTAssertNil(Calibrator.summarize(speeds: [1, 2, 3], orientations: sway(amplitudeDegrees: 0.1, count: 3)))
    }

    func testShakierHeadGetsWiderThresholdsWithinLimits() {
        let calm = Calibrator.parameters(for: StillnessMeasurement(typicalSpeed: 0.8, wander: 0.06, sampleCount: 500))
        let shaky = Calibrator.parameters(for: StillnessMeasurement(typicalSpeed: 2.5, wander: 0.2, sampleCount: 500))
        XCTAssertGreaterThan(shaky.restEnterDegPerSec, calm.restEnterDegPerSec)
        XCTAssertGreaterThan(shaky.lockBreakDegrees, calm.lockBreakDegrees)
        XCTAssertGreaterThan(shaky.restExitDegPerSec, shaky.restEnterDegPerSec)
        let wild = Calibrator.parameters(for: StillnessMeasurement(typicalSpeed: 90, wander: 30, sampleCount: 500))
        XCTAssertEqual(wild.restEnterDegPerSec, 5)
        XCTAssertEqual(wild.lockBreakDegrees, 0.6)
    }

    /// The fitted lock holds through the measured tremor and still opens on a real turn.
    func testFittedLockSurvivesTheMeasuredTremor() {
        let measurement = StillnessMeasurement(typicalSpeed: 1.8, wander: 0.15, sampleCount: 500)
        let params = Calibrator.parameters(for: measurement)
        var stabilizer = Stabilizer()
        let dt = 1.0 / 120
        var lockedFrames = 0
        var outputs: [Double] = []
        for index in 0..<1200 {
            let yaw = 0.15 * sin(Double(index) * 0.04)
            let pose = Pose(orientation: simd_quatd(yaw: radians(yaw), pitch: 0), position: .zero)
            let output = stabilizer.process(raw: pose, speed: radians(1.2), dt: dt, params: params)
            if index >= 240 {
                if output.isLocked { lockedFrames += 1 }
                outputs.append(degrees(output.pose.orientation.yaw))
            }
        }
        XCTAssertEqual(lockedFrames, 960)
        XCTAssertEqual(outputs.max()!, outputs.min()!, accuracy: 1e-12)
        let turned = stabilizer.process(raw: Pose(orientation: simd_quatd(yaw: radians(3), pitch: 0), position: .zero),
                                        speed: radians(40), dt: dt, params: params)
        XCTAssertFalse(turned.isLocked)
    }
}
