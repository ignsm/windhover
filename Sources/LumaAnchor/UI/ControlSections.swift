import SwiftUI

/// Where the screen sits, how large it is and what happens when the head turns away.
struct ScreenSection: View {
    @Bindable var model: AppModel

    var body: some View {
        PanelSection(title: "Screen") {
            Picker("Screen", selection: $model.settings.fixedInRoom) {
                Text("Fixed in the room").tag(true)
                Text("Follows my head").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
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
            ToggleRow(title: "Close-up  \(model.settings.combo(for: .toggleMagnifier).label)",
                      caption: "Enlarges the screen to read small details. You see a part of it and look around "
                          + "for the rest.",
                      isOn: $model.settings.magnifierOn)
            if model.settings.magnifierOn {
                Picker("Close-up size", selection: $model.settings.magnifierZoom) {
                    ForEach(Settings.magnifierSteps, id: \.self) { Text("\(Int($0 * 100))%").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if model.settings.fixedInRoom {
                StackedRow(title: "When I turn away") {
                    Picker("When I turn away", selection: $model.settings.keepInView) {
                        Text("Stay put").tag(false)
                        Text("Come along").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text(model.settings.keepInView
                        ? "The screen stays in place until half of it is out of view, then follows."
                        : "The screen never moves; turn far enough and it is out of view.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var sizeValue: String {
        let percent = Int((model.settings.effectiveZoom * 100).rounded())
        return String(format: "%d%% · like %.1f m away", percent, model.settings.distanceMetres)
    }
}

/// Text rendering choice and sharpening.
struct PictureSection: View {
    @Bindable var model: AppModel

    var body: some View {
        PanelSection(title: "Picture") {
            StackedRow(title: "Text") {
                Picker("Text", selection: $model.settings.projection) {
                    Text(ProjectionMode.flatPan.title).tag(ProjectionMode.flatPan)
                    Text(ProjectionMode.perspective.title).tag(ProjectionMode.perspective)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(model.settings.projection == .flatPan
                    ? "The screen always faces you; at rest every pixel is copied exactly."
                    : "The screen behaves like a real flat monitor, slightly softer away from its centre.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            StackedRow(title: "Sharpness", value: "\(Int((model.settings.sharpness * 100).rounded()))%") {
                Slider(value: $model.settings.sharpness, in: 0...1, step: 0.05)
            }
        }
    }
}

/// Stabilization switch, strength and tuning to the wearer.
struct SteadinessSection: View {
    @Bindable var model: AppModel

    var body: some View {
        PanelSection(title: "Steadiness") {
            ToggleRow(title: "Stabilization  \(model.settings.combo(for: .toggleStabilization).label)",
                      caption: "Holds the screen still against small head tremor.",
                      isOn: $model.settings.stabilizationEnabled)
            if model.settings.stabilizationEnabled, model.settings.fixedInRoom {
                Picker("Strength", selection: $model.settings.preset) {
                    ForEach(StabilizationPreset.strengths) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HStack(spacing: 12) {
                    Button("Tune to My Head…", action: model.calibrateStabilization)
                        .disabled(!model.canCalibrate)
                    CalibrationStatus(model: model)
                }
            }
        }
    }
}
