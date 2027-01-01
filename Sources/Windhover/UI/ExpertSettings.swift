import SwiftUI

struct ExpertSettings: View {
    @Bindable var model: AppModel
    @State private var confirmsReset = false

    var body: some View {
        Section("Optics") {
            SliderRow(title: "Diagonal field of view", value: $model.settings.diagonalFOVDegrees, range: 40...60,
                      step: 0.5, format: "%.1f", unit: "°",
                      note: "If the screen swims when you turn your head, adjust this until it stays put.")
        }
        Section("Timing") {
            Toggle("Read the head pose right before drawing", isOn: $model.settings.latePoseSampling)
            Picker("Pose prediction", selection: $model.settings.predictionMode) {
                ForEach(PredictionMode.allCases) { Text($0.title).tag($0) }
            }
            if model.settings.predictionMode == .manual {
                SliderRow(title: "Prediction time", value: $model.settings.manualPredictionMs, range: 0...30,
                          step: 0.5, format: "%.1f", unit: "ms")
            }
        }
        Section {
            Picker("Texture sampling", selection: $model.settings.sampling) {
                ForEach(SamplingMode.allCases) { Text($0.title).tag($0) }
            }
            Picker("Capture resolution", selection: $model.settings.captureScale) {
                ForEach(CaptureScale.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Turn display mirroring off while showing", isOn: $model.settings.manageMirroring)
        } header: {
            Text("Desktop")
        } footer: {
            Text("Auto captures one texel per point at 100% size, which maps 1:1 to the glasses, and native pixels at any other size.")
        }
        Section {
            Toggle("Save the camera picture with each video", isOn: $model.settings.savesCameraWithVideos)
        } header: {
            Text("Hand gesture recordings")
        } footer: {
            Text("While a video is recorded with hand tracking on, the raw picture of the glasses camera is saved "
                + "to ~/Library/Logs/Windhover next to the hand log. It shows your room and is large: "
                + "about 150 MB a minute. Nothing is sent anywhere; delete the files when you are done.")
        }
        Section {
            Button("Reset All Settings…") { confirmsReset = true }
                .confirmationDialog("Reset all settings?", isPresented: $confirmsReset) {
                    Button("Reset", role: .destructive, action: model.resetToDefaults)
                } message: {
                    Text("Size, stabilization tuning and shortcuts go back to their defaults.")
                }
        }
    }
}
