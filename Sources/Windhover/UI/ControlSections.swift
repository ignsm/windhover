import SwiftUI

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
