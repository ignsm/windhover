import SwiftUI

struct ScreenPane: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Picker("The screen is", selection: $model.settings.fixedInRoom) {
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
        } header: {
            Text("Position")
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
                Picker("How many", selection: $model.settings.screenCount) {
                    ForEach(1...Settings.maximumScreenCount, id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                if model.settings.screenCount > 1 {
                    ScreenArrangement(mainIndex: $model.settings.mainScreenIndex, count: model.settings.screenCount)
                }
            } header: {
                Text("Screens")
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
                LabeledContent("Screen size", value: sizeValue)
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
        } header: {
            Text("Size")
        } footer: {
            Text("Smaller looks farther away. 100% is the sharpest.")
        }

        PictureSections(model: model)

        Section {
            Toggle("Lean in to look closer (6DoF)", isOn: $model.settings.leanIn)
            Toggle("Stay level with the room when the head tilts", isOn: $model.settings.rollCompensation)
        } header: {
            Text("Head movement")
        } footer: {
            Text("Leaning in needs a lit room with some detail in view, and a few seconds to learn it.")
        }

        Section {
            SliderRow(title: "Turn the picture by", value: $model.settings.tiltDegrees, range: Settings.tiltRange, step: 0.1,
                      format: "%+.1f", unit: "°")
            LabeledContent("Back to level") {
                Button("Reset") { model.settings.tiltDegrees = 0 }.disabled(model.settings.tiltDegrees == 0)
            }
        } header: {
            Text("Tilt")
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
