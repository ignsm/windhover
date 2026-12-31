import SwiftUI

struct ScreenSection: View {
    @Bindable var model: AppModel

    var body: some View {
        PanelSection(title: "Screen") {
            ChoiceBar(options: [(true, "Fixed in the room"), (false, "Follows my head")],
                      selection: $model.settings.fixedInRoom)
            if VirtualDisplays.isAvailable {
                StackedRow(title: "Screens") {
                    ChoiceBar(options: (1...Settings.maximumScreenCount).map { ($0, "\($0)") },
                              selection: $model.settings.screenCount)
                    Text("Extra screens stand beside this one in an arc. macOS treats them as real displays: "
                        + "drag windows onto them. They go away on Stop.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.settings.screenCount > 1 {
                        ScreenArrangement(mainIndex: $model.settings.mainScreenIndex,
                                          count: model.settings.screenCount)
                        Text("Drag the main screen to where it should stand. Recenter puts it in front of you.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            StackedRow(title: "Size", value: sizeValue) {
                Slider(value: $model.settings.zoom, in: Settings.zoomRange)
                    .disabled(model.settings.magnifierOn)
                HStack {
                    Text("Smaller looks farther away. 100% is the sharpest.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Fit Desktop", action: model.fitZoomToView)
                        .controlSize(.large)
                        .disabled(!model.isShowing || model.settings.content != .desktop)
                        .help("Largest size at which the whole desktop is in view")
                }
            }
            ToggleRow(title: "Close-up  \(model.settings.shortcutLabel(for: .toggleMagnifier))",
                      caption: "Enlarges the screen to read small details. You see a part of it and look around "
                          + "for the rest.",
                      isOn: $model.settings.magnifierOn)
            if model.settings.magnifierOn {
                ChoiceBar(options: Settings.magnifierSteps.map { ($0, "\(Int($0 * 100))%") },
                          selection: $model.settings.magnifierZoom)
            }
            if model.settings.fixedInRoom {
                StackedRow(title: "When I turn away") {
                    ChoiceBar(options: [(false, "Stay put"), (true, "Come along")],
                              selection: $model.settings.keepInView)
                    Text(model.settings.keepInView
                        ? "The screen stays in place until most of it is out of view, then follows. "
                            + "Look back and it is where it was."
                        : "The screen never moves; turn far enough and it is out of view.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ToggleRow(title: "Show the room when I turn away",
                      caption: model.cameraProblem ?? "Uses the camera in the glasses. The view is a little late "
                          + "and not to scale.",
                      isOn: $model.settings.showSurroundings)
        }
    }

    private var sizeValue: String {
        let percent = Int((model.settings.effectiveZoom * 100).rounded())
        return String(format: "%d%% · like %.1f m away", percent, model.settings.distanceMetres)
    }
}

struct PictureSection: View {
    @Bindable var model: AppModel

    var body: some View {
        PanelSection(title: "Picture") {
            StackedRow(title: "Text") {
                ChoiceBar(options: [(ProjectionMode.flatPan, ProjectionMode.flatPan.title),
                                    (ProjectionMode.perspective, ProjectionMode.perspective.title)],
                          selection: $model.settings.projection)
                Text(model.settings.projection == .flatPan
                    ? "The screen always faces you; at rest every pixel is copied exactly."
                    : "The screen behaves like a real flat monitor, slightly softer away from its centre.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            StackedRow(title: "Sharpness", value: "\(Int((model.settings.sharpness * 100).rounded()))%") {
                Slider(value: $model.settings.sharpness, in: 0...1)
            }
        }
    }
}

struct SteadinessSection: View {
    @Bindable var model: AppModel

    var body: some View {
        PanelSection(title: "Steadiness") {
            ToggleRow(title: "Stabilization  \(model.settings.shortcutLabel(for: .toggleStabilization))",
                      caption: "Holds the screen still against small head tremor.",
                      isOn: $model.settings.stabilizationEnabled)
            if model.settings.stabilizationEnabled, model.settings.fixedInRoom {
                ChoiceBar(options: StabilizationPreset.strengths.map { ($0, $0.title) },
                          selection: $model.settings.preset)
                HStack(spacing: 12) {
                    Button("Tune to My Head…", action: model.calibrateStabilization)
                        .controlSize(.large)
                        .disabled(!model.canCalibrate)
                    CalibrationStatus(model: model)
                }
            }
        }
    }
}
