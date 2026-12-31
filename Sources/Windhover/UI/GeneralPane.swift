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
        .onAppear { opensAtLogin = SMAppService.mainApp.status == .enabled }
    }

    private func setOpensAtLogin(_ wanted: Bool) {
        do {
            if wanted {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            problem = nil
        } catch {
            problem = "macOS did not change the login item: \(error.localizedDescription)"
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
