import SwiftUI

/// Progress and result of tuning the stabilization to the wearer.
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

struct VoiceSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Toggle("Listen for voice commands", isOn: $model.settings.voiceEnabled)
            Picker("Listen", selection: $model.settings.voiceHoldToTalk) {
                Text("All the time, after the wake word").tag(false)
                Text("Only while I hold \(model.settings.combo(for: .talk).label)").tag(true)
            }
            Picker("Language", selection: $model.settings.voiceLanguage) {
                ForEach(VoiceLanguage.allCases) { Text($0.title).tag($0) }
            }
            if let problem = model.voiceProblem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            if model.settings.voiceEnabled {
                LabeledContent("Heard just now") {
                    Text(model.voiceHeard.isEmpty ? "Nothing yet" : model.voiceHeard).foregroundStyle(.secondary)
                }
            }
            ForEach(model.settings.voiceLanguage.examples, id: \.command) { example in
                LabeledContent(title(example.command)) {
                    Text("“\(example.phrase)”").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Voice commands")
        } footer: {
            Text("Speech is recognised on this Mac and is not sent anywhere. Say the wake word first, then the command, in the language chosen above. While the shortcut is held the wake word is not needed.")
        }
    }

    private func title(_ command: VoiceCommand) -> String {
        switch command {
        case .recentre: "Recenter"
        case .zoomIn: "Larger"
        case .zoomOut: "Smaller"
        case .toggleStabilization: "Stabilization on or off"
        case .stop: "Stop showing"
        case .start: "Start showing"
        }
    }
}
