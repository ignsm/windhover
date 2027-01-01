import XCTest
@testable import Windhover

final class CommandTests: XCTestCase {
    func testEveryCommandWithAShortcutHasItsOwnDefault() {
        let combos = AppCommand.withShortcut.compactMap(\.defaultCombo)
        XCTAssertEqual(combos.count, AppCommand.withShortcut.count)
        for (index, combo) in combos.enumerated() {
            XCTAssertFalse(combos[(index + 1)...].contains(combo), combo.label)
        }
    }

    func testStoredShortcutIdentifiersStayStable() {
        XCTAssertEqual(AppCommand.allCases.map(\.rawValue), Array(1...12))
        XCTAssertEqual(AppCommand.screenshot.rawValue, 9)
        XCTAssertEqual(AppCommand.stop.rawValue, 5)
        XCTAssertEqual(AppCommand.talk.rawValue, 7)
    }

    func testCustomShortcutReplacesTheDefault() {
        var settings = Settings()
        let custom = KeyCombo(keyCode: 96, modifiers: [], keyName: "F5")
        settings.shortcuts[AppCommand.recentre.id] = custom
        XCTAssertEqual(settings.combo(for: .recentre), custom)
        XCTAssertEqual(settings.combo(for: .zoomIn), AppCommand.zoomIn.defaultCombo)
        XCTAssertEqual(settings.shortcutLabel(for: .recentre), "F5")
    }

    func testKeyComboLabelListsModifiersInSystemOrder() {
        let combo = KeyCombo(keyCode: 15, modifiers: [.command, .shift, .control, .option, .capsLock], keyName: "R")
        XCTAssertEqual(combo.label, "⌃⌥⇧⌘R")
        XCTAssertEqual(combo, KeyCombo(keyCode: 15, modifiers: [.command, .shift, .control, .option], keyName: "R"))
    }

    func testLeanInChoosesTheTrackingModeOfAFixedScreen() {
        var settings = Settings()
        XCTAssertEqual(settings.trackingMode, .threeDoF)
        settings.leanIn = true
        XCTAssertEqual(settings.trackingMode, .sixDoF)
        settings.fixedInRoom = false
        XCTAssertEqual(settings.trackingMode, .off)
        settings.leanIn = false
        XCTAssertEqual(settings.trackingMode, .off)
        settings.leanIn = true
        settings.fixedInRoom = true
        XCTAssertEqual(settings.trackingMode, .sixDoF)
    }

    func testRoomViewNeedsAScreenFixedInTheRoom() {
        var settings = Settings()
        settings.showSurroundings = true
        XCTAssertTrue(settings.showsRoom)
        settings.fixedInRoom = false
        XCTAssertFalse(settings.showsRoom)
    }

    func testCapturePlanFollowsOnlyWhatChangesTheCapture() {
        var settings = Settings()
        let plan = settings.capturePlan
        XCTAssertFalse(plan.nativeScale)
        settings.sharpness = 0.7
        settings.keepInView = false
        XCTAssertEqual(settings.capturePlan, plan)
        settings.zoom = 0.6
        XCTAssertTrue(settings.capturePlan.nativeScale)
        settings.captureScale = .points
        XCTAssertFalse(settings.capturePlan.nativeScale)
        settings.content = .testPattern
        XCTAssertFalse(settings.capturePlan.isDesktop)
    }

    func testEverySettingSurvivesARoundTrip() throws {
        var settings = Settings()
        settings.zoom = 0.65
        settings.screenCount = 3
        settings.startsWhenConnected = false
        settings.recordsVoice = false
        settings.showHands = true
        settings.handGestures = true
        settings.tiltDegrees = -1.5
        settings.glassesKeys = false
        settings.voiceWakeWord = "Luma"
        settings.roomAfterHiddenShare = 0.5
        settings.mainScreenPosition = .right
        settings.mainScreen = .separate
        settings.savesCameraWithVideos = true
        settings.separateResolution = 0.8
        settings.magnifierOn = true
        settings.magnifierZoom = 1.75
        settings.leanIn = true
        settings.preset = .custom
        settings.customStabilization.lockBreakDegrees = 0.3
        settings.stabilizationEnabled = false
        settings.sampling = .nearest
        settings.projection = .perspective
        settings.rollCompensation = true
        settings.keepInView = false
        settings.showSurroundings = true
        settings.sharpness = 0.4
        settings.diagonalFOVDegrees = 49
        settings.predictionMode = .manual
        settings.manualPredictionMs = 3
        settings.latePoseSampling = false
        settings.captureScale = .native
        settings.showCursor = false
        settings.content = .testPattern
        settings.showHUD = true
        settings.manageMirroring = false
        settings.voiceEnabled = true
        settings.voiceLanguage = settings.voiceLanguage == .english ? .russian : .english
        settings.voiceHoldToTalk = true
        settings.shortcuts[AppCommand.talk.id] = KeyCombo(keyCode: 96, modifiers: [], keyName: "F5")
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded, settings)
        let untouched = zip(Mirror(reflecting: settings).children, Mirror(reflecting: Settings()).children)
            .filter { "\($0.value)" == "\($1.value)" }
            .compactMap(\.0.label)
        XCTAssertEqual(untouched, [], "left at the default, so the round trip does not cover it")
    }

    func testSeparateScreenSizesKeepTheGlassesPixelsOneToOne() {
        XCTAssertEqual(SeparateScreen.size(share: 1), CGSize(width: 1920, height: 1200))
        XCTAssertEqual(SeparateScreen.size(share: 0.5), CGSize(width: 960, height: 600))
        for size in SeparateScreen.sizes() {
            XCTAssertEqual(size.width.truncatingRemainder(dividingBy: 2), 0)
            XCTAssertEqual(size.width / size.height, 1.6, accuracy: 0.01)
        }
        XCTAssertEqual(SeparateScreen.share(nearest: 0.93), 0.9)
        XCTAssertEqual(SeparateScreen.share(nearest: 0.3), 0.5)
    }

    func testMacCopyKeepsItsZoom() {
        var settings = Settings()
        settings.zoom = 0.7
        XCTAssertEqual(settings.effectiveZoom, 0.7)
        XCTAssertFalse(settings.displayPlan.isSeparate)
        XCTAssertEqual(settings.pictureScale, 0.7)
    }
}
