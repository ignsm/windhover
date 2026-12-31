import SwiftUI

/// Settings window: everything that is set once and then left alone.
struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        TabView {
            tab("Picture", "rectangle.on.rectangle") {
                Section {
                    Toggle("Lean in to look closer (6DoF)", isOn: $model.settings.leanIn)
                    Toggle("Stay level with the room when the head tilts", isOn: $model.settings.rollCompensation)
                    Toggle("Show the pointer", isOn: $model.settings.showCursor)
                } footer: {
                    Text("Leaning in needs a lit room with some detail in view, and a few seconds to learn it.")
                }
            }
            tab("Stabilization", "scope") { StabilizationSettingsView(model: model) }
            tab("Shortcuts", "keyboard") {
                Section {
                    ForEach(HotKeyAction.allCases) { ShortcutRow(action: $0, model: model) }
                } footer: {
                    Text("Press Change, then the keys. A function key works alone; other keys need ⌃, ⌥ or ⌘.")
                }
            }
            tab("Voice", "mic") { VoiceSection(model: model) }
            tab("Expert", "wrench.and.screwdriver") { ExpertSettings(model: model) }
        }
        .frame(width: 600, height: 620)
    }

    private func tab<Content: View>(_ title: String, _ image: String,
                                    @ViewBuilder content: () -> Content) -> some View {
        Form(content: content)
            .formStyle(.grouped)
            .tabItem { Label(title, systemImage: image) }
    }
}

/// Values that rarely need touching: optics, timing and how the desktop is read.
struct ExpertSettings: View {
    @Bindable var model: AppModel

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
    }
}
