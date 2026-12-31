import Foundation
import Metal
import simd

/// Headless checks run with `LumaAnchor --selftest`: opens no window and
/// changes no display. Renders off screen and, when the glasses are plugged
/// in, reads the real tracker through the same per-frame code as the app.
enum SelfTest {
    static func run() -> Bool {
        print("LumaAnchor self-test, VITURE SDK \(HeadTracker.sdkVersion)")
        var passed = true
        do {
            passed = try RenderSelfTest.run() && passed
        } catch {
            print("FAIL render setup: \(error.localizedDescription)")
            passed = false
        }
        passed = trackerCheck() && passed
        print(passed ? "SELF-TEST PASSED" : "SELF-TEST FAILED")
        return passed
    }

    private static func trackerCheck() -> Bool {
        guard let product = GlassesMonitor.connectedProductID() else {
            print("SKIP tracker: glasses are not connected")
            return true
        }
        print(String(format: "Glasses found, product 0x%04X", product))
        var passed = true
        for sixDoF in [false, true] {
            let tracker = HeadTracker()
            do {
                try tracker.open(productID: product, sixDoF: sixDoF)
            } catch {
                print("FAIL tracker open (\(sixDoF ? "6DoF" : "3DoF")): \(error.localizedDescription)")
                passed = false
                continue
            }
            print("\(sixDoF ? "6DoF" : "3DoF") open, firmware \(tracker.info.firmware)")
            Thread.sleep(forTimeInterval: sixDoF ? 4 : 1.5)
            for preset in [StabilizationPreset.off, .medium, .high] {
                passed = measure(tracker: tracker, sixDoF: sixDoF, preset: preset) && passed
            }
            tracker.close()
        }
        return passed
    }

    /// Runs three seconds of real poses through the frame pipeline at 120 Hz.
    private static func measure(tracker: HeadTracker, sixDoF: Bool, preset: StabilizationPreset) -> Bool {
        var config = RenderConfig()
        config.settings = Settings()
        config.settings.trackingMode = sixDoF ? .sixDoF : .threeDoF
        config.settings.preset = preset
        var pipeline = FramePipeline()
        let size = SIMD2<Double>(1920, 1200)
        var poseTimes: [Double] = []
        var frames = 0, active = 0, resting = 0, locked = 0, stable = 0
        var speedSum = 0.0
        let interval = 1.0 / 120
        let begin = ProcessInfo.processInfo.systemUptime
        while frames < 360 {
            let now = ProcessInfo.processInfo.systemUptime
            let result = pipeline.prepare(config: config, tracker: tracker, textureSize: size, pointSize: size,
                                          timing: FrameTiming(now: now, presentation: now + interval))
            frames += 1
            poseTimes.append(result.poseCallSeconds * 1000)
            if result.trackerActive { active += 1 }
            if result.trackerStable { stable += 1 }
            if result.stabilizer.isResting { resting += 1 }
            if result.stabilizer.isLocked { locked += 1 }
            speedSum += degrees(result.headSpeed)
            let next = begin + Double(frames) * interval
            Thread.sleep(forTimeInterval: max(next - ProcessInfo.processInfo.systemUptime, 0))
        }
        let imu = tracker.imuState()
        let raw = pipeline.rawJitter.reading, out = pipeline.outputJitter.reading
        print(String(format: "  %@ %@: pose read %.3f ms avg / %.3f max, IMU %.0f Hz, head %.2f deg/s, stable %d%%, rest %d%%, locked %d%%",
                     sixDoF ? "6DoF" : "3DoF", preset.title, poseTimes.reduce(0, +) / Double(frames),
                     poseTimes.max() ?? 0, imu.imuRate, speedSum / Double(frames), stable * 100 / frames,
                     resting * 100 / frames, locked * 100 / frames))
        print(String(format: "      jitter last 0.5 s: raw %.3f px rms (%.2f p-p) -> output %.3f px rms (%.2f p-p)",
                     raw.rms, raw.peakToPeak, out.rms, out.peakToPeak))
        let ok = active == frames && imu.imuRate > 500
        if !ok { print("FAIL tracker delivered no pose or the IMU rate is too low") }
        return ok
    }
}
