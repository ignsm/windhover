import SwiftUI

/// Size, close-up, keep-in-view and content of the virtual screen.
struct ScreenSection: View {
    @Bindable var model: AppModel

    var body: some View {
        PanelSection(title: "Screen") {
            StackedRow(title: "Size", value: sizeValue) {
                Slider(value: $model.settings.zoom, in: Settings.zoomRange, step: 0.01)
                    .disabled(model.settings.magnifierOn)
                HStack {
                    Text("Smaller looks farther away. 100% is the sharpest.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Fit Desktop", action: model.fitZoomToView)
                        .disabled(!model.isShowing || model.settings.content != .desktop)
                        .help("Largest size at which the whole desktop is in view")
                }
            }
            ToggleRow(title: "Close-up",
                      caption: "Enlarges the screen to read small details. You see a part of it and look around "
                          + "for the rest. \(model.settings.combo(for: .toggleMagnifier).label)",
                      isOn: $model.settings.magnifierOn)
            if model.settings.magnifierOn {
                Picker("Close-up size", selection: $model.settings.magnifierZoom) {
                    ForEach(Settings.magnifierSteps, id: \.self) { Text("\(Int($0 * 100))%").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            ToggleRow(title: "Keep in view",
                      caption: "The screen stays in place until a head turn would cut it off, then moves along.",
                      isOn: $model.settings.keepInView)
            StackedRow(title: "Sharpness", value: "\(Int((model.settings.sharpness * 100).rounded()))%") {
                Slider(value: $model.settings.sharpness, in: 0...1, step: 0.05)
            }
        }
    }

    private var sizeValue: String {
        let percent = Int((model.settings.effectiveZoom * 100).rounded())
        return String(format: "%d%% · like %.1f m away", percent, model.settings.distanceMetres)
    }
}

/// Head tracking mode, stabilization and refresh rate.
struct MotionSection: View {
    @Bindable var model: AppModel

    var body: some View {
        PanelSection(title: "Head movement") {
            StackedRow(title: "Tracking") {
                Picker("Tracking", selection: $model.settings.trackingMode) {
                    ForEach(TrackingMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            ToggleRow(title: "Stabilization",
                      caption: "Holds the screen still against small head tremor. "
                          + model.settings.combo(for: .toggleStabilization).label,
                      isOn: $model.settings.stabilizationEnabled)
            if model.settings.stabilizationEnabled {
                Picker("Strength", selection: $model.settings.preset) {
                    ForEach(StabilizationPreset.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if model.refreshRates.count > 1 {
                LabeledContent("Refresh rate") {
                    Picker("Refresh rate", selection: $model.settings.refreshRate) {
                        Text("Highest").tag(0)
                        ForEach(model.refreshRates, id: \.self) { Text("\($0) Hz").tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }
}
