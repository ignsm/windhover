import simd
import XCTest
@testable import Windhover

final class VoiceCommandParserTests: XCTestCase {
    func testCommandAfterTheTranscriptStartsOverIsHeard() {
        var parser = VoiceCommandParser(language: .russian)
        XCTAssertEqual(parser.consume("виндховер центр"), [.recentre])
        XCTAssertEqual(parser.consume("виндховер центр"), [])
        XCTAssertEqual(parser.consume("виндховер"), [])
        XCTAssertEqual(parser.consume("виндховер ближе"), [.zoomIn])
    }

    func testCommandNeedsTheWakeWord() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("please stop the meeting and zoom in"), [])
        XCTAssertEqual(parser.consume("please stop the meeting and zoom in windhover center"), [.recentre])
    }

    func testGrowingTranscriptFiresEachCommandOnce() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("Windhover"), [])
        XCTAssertEqual(parser.consume("Windhover zoom"), [])
        XCTAssertEqual(parser.consume("Windhover zoom out"), [.zoomOut])
        XCTAssertEqual(parser.consume("Windhover zoom out a bit"), [])
        XCTAssertEqual(parser.consume("Windhover zoom out a bit Windhover closer"), [.zoomIn])
        parser.reset()
        XCTAssertEqual(parser.consume("Windhover closer"), [.zoomIn])
    }

    func testZoomInAndZoomOutAreToldApart() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("windhover zoom in windhover zoom out windhover farther windhover bigger"),
                       [.zoomIn, .zoomOut, .zoomOut, .zoomIn])
    }

    func testCommandFarFromTheWakeWordIsIgnored() {
        var parser = VoiceCommandParser(language: .english)
        XCTAssertEqual(parser.consume("windhover is the name of the app that I found last week so stop"), [])
    }

    func testRussianPhrases() {
        var parser = VoiceCommandParser(language: .russian)
        XCTAssertEqual(parser.consume("Виндховер, по центру"), [.recentre])
        XCTAssertEqual(parser.consume("Виндховер, по центру. Виндховер дальше"), [.zoomOut])
        XCTAssertEqual(parser.consume("Виндховер, по центру. Виндховер дальше виндховер ближе виндховер стабилизацию виндховер стоп"),
                       [.zoomIn, .toggleStabilization, .stop])
    }

    func testEveryCommandHasAnExampleInBothLanguages() {
        for language in VoiceLanguage.allCases {
            XCTAssertEqual(Set(language.examples.map(\.command)), Set(AppCommand.spoken))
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
        let calm = Calibrator.parameters(for: StillnessMeasurement(typicalSpeed: 0.8, wander: 0.06))
        let shaky = Calibrator.parameters(for: StillnessMeasurement(typicalSpeed: 2.5, wander: 0.2))
        XCTAssertGreaterThan(shaky.restEnterDegPerSec, calm.restEnterDegPerSec)
        XCTAssertGreaterThan(shaky.lockBreakDegrees, calm.lockBreakDegrees)
        XCTAssertGreaterThan(shaky.restExitDegPerSec, shaky.restEnterDegPerSec)
        let wild = Calibrator.parameters(for: StillnessMeasurement(typicalSpeed: 90, wander: 30))
        XCTAssertEqual(wild.restEnterDegPerSec, 5)
        XCTAssertEqual(wild.lockBreakDegrees, 0.6)
    }

    func testFittedLockSurvivesTheMeasuredTremor() {
        let measurement = StillnessMeasurement(typicalSpeed: 1.8, wander: 0.15)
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
