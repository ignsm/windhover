import SwiftUI

struct AdvancedSettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            CalibrationSection(model: model)
            StabilizationSettingsView(model: model)

            Section {
                Picker("Texture sampling", selection: $model.settings.sampling) {
                    ForEach(SamplingMode.allCases) { Text($0.title).tag($0) }
                }
                Picker("Projection", selection: $model.settings.projection) {
                    ForEach(ProjectionMode.allCases) { Text($0.title).tag($0) }
                }
                SliderRow(title: "Sharpening", value: $model.settings.sharpness, range: 0...1, step: 0.05,
                          format: "%.2f", note: "0 leaves the picture untouched. Higher values make text edges crisper.")
                Toggle("Keep the monitor in view when the head turns away", isOn: $model.settings.keepInView)
                Toggle("Stay level with the room when the head tilts", isOn: $model.settings.rollCompensation)
            } header: {
                Text("Picture")
            } footer: {
                Text("Flat pan moves the picture without perspective. With “stay level with the room” off and pixel snap on, a resting picture is copied pixel for pixel, as with a direct connection.")
            }

            Section("Geometry") {
                SliderRow(title: "Diagonal field of view", value: $model.settings.diagonalFOVDegrees, range: 40...60,
                          step: 0.5, format: "%.1f", unit: "°",
                          note: "If the monitor swims when you turn your head, adjust this until it stays put.")
            }

            Section("Latency") {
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
                Picker("Capture resolution", selection: $model.settings.captureScale) {
                    ForEach(CaptureScale.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Show the pointer", isOn: $model.settings.showCursor)
                Toggle("Turn display mirroring off while showing", isOn: $model.settings.manageMirroring)
            } header: {
                Text("Desktop capture")
            } footer: {
                Text("Auto captures one texel per point at 100% zoom, which maps 1:1 to the glasses, and native pixels at any other zoom.")
            }

            VoiceSection(model: model)

            Section("Shortcuts") {
                ForEach(HotKeyAction.allCases) { ShortcutRow(action: $0, model: model) }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 560, idealHeight: 760)
    }
}
