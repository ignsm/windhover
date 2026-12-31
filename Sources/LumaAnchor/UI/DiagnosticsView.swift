import SwiftUI

struct DiagnosticsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                Picker("Picture in the glasses", selection: $model.settings.content) {
                    ForEach(ContentSource.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Freeze the head pose, keep drawing", isOn: $model.freezePose)
                Toggle("Show these readings inside the glasses", isOn: $model.settings.showHUD)
            } header: {
                Text("Test mode")
            } footer: {
                Text("The test chart has 1-pixel lines, small text and a checkerboard for judging sharpness and shimmer. With the pose frozen the picture no longer depends on tracking. If the shimmer stays, it comes from resampling or the display; if it goes away, it comes from tracking noise.")
            }

            if model.isShowing {
                readings
            } else {
                Section { Text("Press Start to see live readings.").foregroundStyle(.secondary) }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 560, idealHeight: 780)
    }

    @ViewBuilder private var readings: some View {
        let d = model.diagnostics
        Section("Rendering") {
            row("Frame rate", String(format: "%.1f fps", d.framesPerSecond))
            row("Frame work time", String(format: "%.2f ms", d.frameTimeMs))
            row("Longest frame gap", String(format: "%.2f ms", d.worstFrameTimeMs))
            row("Desktop capture", String(format: "%.0f fps, %.0f × %.0f", d.captureFramesPerSecond,
                                          d.sourcePixels.x, d.sourcePixels.y))
            row("Source texels per display pixel", String(format: "%.3f", d.texelsPerPixel))
        }
        Section {
            row("State", stateText(d))
            row("Raw tracking", jitterText(d.rawJitter))
            row("After stabilization", jitterText(d.outputJitter))
            row("Measured rest noise", String(format: "%.4f°", d.restNoiseDegrees))
            row("Dead zone now", String(format: "%.4f°", d.deadZoneDegrees))
        } header: {
            Text("Micro-jitter of the monitor centre, last half second")
        } footer: {
            Text("Hold your head still to read these. One pixel is about 0.023°.")
        }
        Section("Head tracking") {
            row("Tracker", d.trackerActive ? (d.trackerStable ? "Stable" : "Converging") : "Off")
            row("IMU rate", String(format: "%.0f Hz", d.imuRateHz))
            row("Head speed", String(format: "%.2f °/s", d.headSpeedDegPerSec))
            row("Pose read time", String(format: "%.3f ms", d.poseCallMs))
            row("Prediction", String(format: "%.1f ms", d.predictionMs))
            row("Raw yaw / pitch / roll", anglesText(d.rawAngles))
            row("Filtered yaw / pitch / roll", anglesText(d.filteredAngles))
            if model.settings.trackingMode == .sixDoF {
                row("Raw position", positionText(d.rawPositionMM))
                row("Filtered position", positionText(d.filteredPositionMM))
            }
        }
        Section("Gyro noise, last 3 seconds") {
            NoiseChart(samples: model.gyroHistory)
                .frame(height: 120)
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent(title) { Text(value).monospacedDigit() }
    }

    private func stateText(_ d: DiagnosticsSnapshot) -> String {
        var parts = [d.isFrozen ? "Pose frozen" : d.isLocked ? "At rest, locked" : d.isResting ? "At rest" : "Moving"]
        if d.isPixelSnapped { parts.append("pixel snap") }
        return parts.joined(separator: ", ")
    }

    private func jitterText(_ reading: JitterMeter.Reading) -> String {
        String(format: "%.3f px RMS, %.2f px peak to peak", reading.rms, reading.peakToPeak)
    }

    private func anglesText(_ a: SIMD3<Double>) -> String {
        String(format: "%+.3f°  %+.3f°  %+.3f°", a.x, a.y, a.z)
    }

    private func positionText(_ p: SIMD3<Double>) -> String {
        String(format: "%+.1f  %+.1f  %+.1f mm", p.x, p.y, p.z)
    }
}

/// Line chart of the gyro noise in degrees per second.
struct NoiseChart: View {
    let samples: [Float]

    var body: some View {
        let peak = max(samples.max() ?? 0, 0.01)
        VStack(alignment: .leading, spacing: 6) {
            Canvas { context, size in
                guard samples.count > 1 else { return }
                var path = Path()
                for (index, sample) in samples.enumerated() {
                    let x = size.width * CGFloat(index) / CGFloat(samples.count - 1)
                    let y = size.height * (1 - CGFloat(sample / peak))
                    if index == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                context.stroke(path, with: .color(.accentColor), lineWidth: 1)
            }
            Text(String(format: "Peak %.2f °/s", degrees(Double(peak))))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
