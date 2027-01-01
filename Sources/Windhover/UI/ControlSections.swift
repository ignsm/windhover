import SwiftUI

struct ScreenPane: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Picker("Position", selection: $model.settings.fixedInRoom) {
                Text("Fixed in the room").tag(true)
                Text("Follows my head").tag(false)
            }
            .pickerStyle(.segmented)
            if model.settings.fixedInRoom {
                Picker("When I turn away", selection: $model.settings.keepInView) {
                    Text("Stay put").tag(false)
                    Text("Come along").tag(true)
                }
                .pickerStyle(.segmented)
            }
        } footer: {
            if model.settings.fixedInRoom {
                Text(model.settings.keepInView
                    ? "Come along: the screen stays in place until most of it is out of view, then follows. "
                        + "Look back and it is where it was."
                    : "Stay put: the screen never moves; turn far enough and it is out of view.")
            }
        }

        if VirtualDisplays.isAvailable {
            Section {
                Picker("Screens", selection: $model.settings.screenCount) {
                    ForEach(1...Settings.maximumScreenCount, id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                if model.settings.screenCount > 1 {
                    ScreenArrangement(mainIndex: $model.settings.mainScreenIndex, count: model.settings.screenCount)
                }
            } footer: {
                Text(model.settings.screenCount > 1
                    ? "Drag the main screen to where it should stand. Recenter puts it in front of you. "
                        + "macOS treats the extra screens as real displays; they go away on Stop."
                    : "Extra screens stand beside this one in an arc. macOS treats them as real displays: "
                        + "drag windows onto them. They go away on Stop.")
            }
        }

        Section {
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("Size", value: sizeValue)
                Slider(value: $model.settings.zoom, in: Settings.zoomRange)
                    .disabled(model.settings.magnifierOn)
            }
            LabeledContent("Largest size with the whole desktop in view") {
                Button("Fit Desktop", action: model.fitZoomToView)
                    .disabled(!model.isShowing || model.settings.content != .desktop)
            }
            Toggle(isOn: $model.settings.magnifierOn) {
                Text("Close-up  \(model.settings.shortcutLabel(for: .toggleMagnifier))")
                Text("Enlarges the screen to read small details. You see a part of it and look around for the rest.")
            }
            if model.settings.magnifierOn {
                Picker("Close-up size", selection: $model.settings.magnifierZoom) {
                    ForEach(Settings.magnifierSteps, id: \.self) { Text("\(Int($0 * 100))%").tag($0) }
                }
                .pickerStyle(.segmented)
            }
        } footer: {
            Text("Smaller looks farther away. 100% is the sharpest.")
        }

        Section {
            Toggle("Lean in to look closer (6DoF)", isOn: $model.settings.leanIn)
            Toggle("Stay level with the room when the head tilts", isOn: $model.settings.rollCompensation)
        } footer: {
            Text("Leaning in needs a lit room with some detail in view, and a few seconds to learn it.")
        }

        Section {
            SliderRow(title: "Tilt", value: $model.settings.tiltDegrees, range: Settings.tiltRange, step: 0.1,
                      format: "%+.1f", unit: "°")
            LabeledContent("Back to level") {
                Button("Reset") { model.settings.tiltDegrees = 0 }.disabled(model.settings.tiltDegrees == 0)
            }
        } footer: {
            Text("Turns the picture if it looks tilted because the glasses sit a little crooked. "
                + "Plus turns it clockwise. Any tilt makes text slightly softer.")
        }
    }

    private var sizeValue: String {
        let percent = Int((model.settings.effectiveZoom * 100).rounded())
        return String(format: "%d%% · like a %d-inch screen %.1f m away", percent,
                      Int(model.settings.screenDiagonalInches.rounded()), model.settings.distanceMetres)
    }
}

struct PicturePane: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Picker("Text", selection: $model.settings.projection) {
                Text(ProjectionMode.flatPan.title).tag(ProjectionMode.flatPan)
                Text(ProjectionMode.perspective.title).tag(ProjectionMode.perspective)
            }
            .pickerStyle(.segmented)
        } footer: {
            Text(model.settings.projection == .flatPan
                ? "The screen always faces you; at rest every pixel is copied exactly."
                : "The screen behaves like a real flat monitor, slightly softer away from its centre.")
        }
        Section {
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("Sharpness", value: "\(Int((model.settings.sharpness * 100).rounded()))%")
                Slider(value: $model.settings.sharpness, in: 0...1)
            }
            Toggle("Show the pointer", isOn: $model.settings.showCursor)
        } footer: {
            Text("Below 100% size the picture has fewer pixels than the desktop, so it is always sharpened to at "
                + "least \(Int(Settings.sharpnessWhenShrunk * 100))%.")
        }
    }
}

struct SteadinessPane: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Toggle(isOn: $model.settings.stabilizationEnabled) {
                Text("Stabilization  \(model.settings.shortcutLabel(for: .toggleStabilization))")
                Text("Holds the screen still against small head tremor.")
            }
            if isTunable {
                LabeledContent {
                    Button("Tune to My Head…", action: model.calibrateStabilization)
                        .disabled(!model.canCalibrate)
                } label: {
                    CalibrationStatus(model: model)
                }
            }
        }
        if isTunable {
            StabilizationSettingsView(model: model)
        }
    }

    private var isTunable: Bool { model.settings.stabilizationEnabled && model.settings.fixedInRoom }
}
