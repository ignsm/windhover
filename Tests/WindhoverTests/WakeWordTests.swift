import XCTest
@testable import Windhover

final class WakeWordTests: XCTestCase {
    func testChosenWakeWordReplacesTheDefault() {
        var parser = VoiceCommandParser(language: .english, wakeWord: " Luma ")
        XCTAssertEqual(parser.consume("glasses center"), [])
        XCTAssertEqual(parser.consume("glasses center luma closer"), [.zoomIn])
    }

    func testEmptyWakeWordFallsBackToTheDefault() {
        var parser = VoiceCommandParser(language: .russian, wakeWord: "  ")
        XCTAssertEqual(parser.consume("очки ближе"), [.zoomIn])
        XCTAssertEqual(VoiceLanguage.english.examples(wakeWord: "")[0].phrase.hasPrefix("Glasses, "), true)
        XCTAssertEqual(VoiceLanguage.english.examples(wakeWord: "Luma")[0].phrase.hasPrefix("Luma, "), true)
    }
}
