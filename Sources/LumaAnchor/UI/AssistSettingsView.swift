import SwiftUI

/// Auto-tuning of the stabilisation and the voice command settings.
struct CalibrationSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            HStack {
                Button("Tune to My Head", action: model.calibrateStabilization)
                    .disabled(!model.canCalibrate)
                Spacer()
                status
            }
        } header: {
            Text("Automatic tuning")
        } footer: {
            Text("Wear the glasses, press Start, then hold your head the way you normally do while reading for five seconds. The rest thresholds and the freeze are fitted to your natural tremor and saved as the Custom preset.")
        }
    }

    @ViewBuilder private var status: some View {
        switch model.calibration {
        case .idle:
            if !model.canCalibrate { Text("Needs tracking to be running").foregroundStyle(.secondary) }
        case .measuring(let progress):
            ProgressView(value: progress).frame(width: 140)
        case .done(let measurement):
            Text(String(format: "Tremor %.1f °/s, sway %.2f°", measurement.typicalSpeed, measurement.wander))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        case .failed:
            Text("No tracking data. Try again.").foregroundStyle(.red)
        }
    }
}

struct VoiceSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Toggle("Listen for voice commands", isOn: $model.settings.voiceEnabled)
            Picker("Language", selection: $model.settings.voiceLanguage) {
                ForEach(VoiceLanguage.allCases) { Text($0.title).tag($0) }
            }
            if let problem = model.voiceProblem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.settings.voiceLanguage.examples, id: \.command) { example in
                LabeledContent(title(example.command)) {
                    Text("“\(example.phrase)”").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Voice commands")
        } footer: {
            Text("Speech is recognised on this Mac and is not sent anywhere. Say the wake word first, then the command.")
        }
    }

    private func title(_ command: VoiceCommand) -> String {
        switch command {
        case .recentre: "Recenter"
        case .zoomIn: "Bring closer"
        case .zoomOut: "Push back"
        case .toggleStabilization: "Stabilization on or off"
        case .stop: "Stop showing"
        case .start: "Start showing"
        }
    }
}
