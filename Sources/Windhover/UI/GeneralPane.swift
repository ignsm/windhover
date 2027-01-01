import ServiceManagement
import SwiftUI

struct GeneralPane: View {
    @Bindable var model: AppModel
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        Section {
            Toggle(isOn: $model.settings.startsWhenConnected) {
                Text("Start showing when the glasses are connected")
                Text("Also when Windhover opens and the glasses are already plugged in.")
            }
            Toggle("Open Windhover when I log in", isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin))
            if let problem {
                Text(problem).foregroundStyle(.red)
            }
        }
        Section("Recordings") {
            Toggle(isOn: $model.settings.recordsVoice) {
                Text("Record the microphone in videos")
                Text("Videos of the glasses then carry your voice.")
            }
            LabeledContent {
                Button("Take Screenshot") { model.perform(.screenshot) }
                Button(model.isRecording ? "Stop Recording" : "Record Video") { model.perform(.toggleRecording) }
            } label: {
                Text("What the glasses show")
                Text("\(model.settings.shortcutLabel(for: .screenshot)) and "
                    + "\(model.settings.shortcutLabel(for: .toggleRecording)). Saved to \(CaptureFolder.url.lastPathComponent).")
            }
            .disabled(!model.isShowing)
        }
        .onAppear { opensAtLogin = SMAppService.mainApp.status == .enabled }
    }

    private func setOpensAtLogin(_ wanted: Bool) {
        do {
            if wanted {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            problem = SMAppService.mainApp.status == .requiresApproval
                ? "Allow Windhover in System Settings → General → Login Items." : nil
        } catch {
            problem = "macOS did not change the login item: \(error.localizedDescription)"
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
