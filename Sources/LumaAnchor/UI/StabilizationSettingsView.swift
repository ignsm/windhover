import SwiftUI

/// Switches and values of every stabilisation mechanism. Editing any of them
/// copies the current preset into Custom, so a preset is never changed in place.
struct StabilizationSettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Picker("Preset", selection: $model.settings.preset) {
                ForEach(StabilizationPreset.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Stabilization on", isOn: $model.settings.stabilizationEnabled)
        } header: {
            Text("Stabilization")
        } footer: {
            Text("Each mechanism below can be switched off alone to compare. Changing a value moves the preset to Custom.")
        }

        Section("Adaptive smoothing (One Euro, quaternion)") {
            Toggle("Smooth the orientation", isOn: param(\.oneEuroEnabled))
            SliderRow(title: "Cut-off at rest", value: param(\.minCutoffHz), range: 0.3...10, format: "%.1f",
                      unit: "Hz", note: "Lower is steadier but reacts later when the head starts to move.")
            SliderRow(title: "Speed response", value: param(\.beta), range: 0...200, format: "%.0f",
                      note: "Higher removes lag during movement.")
        }

        Section("Dead zone") {
            Toggle("Ignore movement smaller than the sensor noise", isOn: param(\.deadZoneEnabled))
            Toggle("Size it from the measured noise", isOn: param(\.deadZoneAuto))
            SliderRow(title: "Fixed radius", value: param(\.deadZoneDegrees), range: 0...0.15, format: "%.3f",
                      unit: "°", note: "Used when the automatic size is off. 0.023° is about one display pixel.")
        }

        Section("Rest and motion") {
            Toggle("Detect rest with hysteresis", isOn: param(\.hysteresisEnabled))
            SliderRow(title: "Enter rest below", value: param(\.restEnterDegPerSec), range: 0.2...5, format: "%.1f",
                      unit: "°/s")
            SliderRow(title: "Leave rest above", value: param(\.restExitDegPerSec), range: 0.5...10, format: "%.1f",
                      unit: "°/s")
            SliderRow(title: "Time under the threshold", value: param(\.restDwellSeconds), range: 0.05...1,
                      format: "%.2f", unit: "s")
            Toggle("Freeze the picture while at rest", isOn: param(\.lockEnabled))
            SliderRow(title: "Release the freeze after", value: param(\.lockBreakDegrees), range: 0.03...0.5,
                      format: "%.2f", unit: "°")
            Toggle("Snap to whole pixels while at rest", isOn: param(\.pixelSnapEnabled))
            Toggle("No pose prediction while at rest", isOn: param(\.adaptivePrediction))
        }

        Section("Position (6DoF)") {
            SliderRow(title: "Cut-off at rest", value: param(\.positionMinCutoffHz), range: 0.2...10, format: "%.1f",
                      unit: "Hz")
            SliderRow(title: "Dead zone", value: param(\.positionDeadZoneMM), range: 0...3, format: "%.1f",
                      unit: "mm")
        }
    }

    private func param<Value>(_ keyPath: WritableKeyPath<StabilizationParams, Value>) -> Binding<Value> {
        Binding(
            get: { model.settings.presetStabilization[keyPath: keyPath] },
            set: { newValue in
                var settings = model.settings
                if settings.preset != .custom {
                    settings.customStabilization = settings.presetStabilization
                    settings.preset = .custom
                }
                settings.customStabilization[keyPath: keyPath] = newValue
                model.settings = settings
            })
    }
}
