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
                Toggle("Keep the monitor level when the head tilts", isOn: $model.settings.rollCompensation)
            } header: {
                Text("Picture")
            } footer: {
                Text("Flat pan moves the picture without perspective. With head tilt compensation off and pixel snap on, a resting picture is copied pixel for pixel, as with a direct connection.")
            }

            Section("Geometry") {
                SliderRow(title: "Diagonal field of view", value: $model.settings.diagonalFOVDegrees, range: 40...60,
                          step: 0.5, format: "%.1f", unit: "°",
                          note: "If the monitor swims when you turn your head, adjust this until it stays put.")
                SliderRow(title: "Monitor distance (6DoF)", value: $model.settings.virtualDistanceMetres,
                          range: 0.5...4, step: 0.1, format: "%.1f", unit: "m")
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
                shortcut("Recenter", .recentre)
                shortcut("Zoom in", .zoomIn)
                shortcut("Zoom out", .zoomOut)
                shortcut("Stabilization on or off", .toggleStabilization)
                shortcut("Stop showing at once", .emergencyStop)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 560, idealHeight: 760)
    }

    private func shortcut(_ title: String, _ action: HotKeyAction) -> some View {
        LabeledContent(title) {
            Text(action.keyLabel).monospaced().foregroundStyle(.secondary)
        }
    }
}
