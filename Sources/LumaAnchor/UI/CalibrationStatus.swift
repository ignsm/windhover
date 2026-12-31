import SwiftUI

struct CalibrationStatus: View {
    @Bindable var model: AppModel

    var body: some View {
        switch model.calibration {
        case .idle:
            Text(model.canCalibrate ? "Hold your head as when reading, for 5 seconds." : "Press Start first.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .measuring(let progress):
            ProgressView(value: progress).frame(width: 140)
        case .done(let measurement):
            Text(String(format: "Tuned. Holds still through sway up to %.2f°.", measurement.wander))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        case .failed:
            Text("No tracking data. Try again.").font(.callout).foregroundStyle(.red)
        }
    }
}
