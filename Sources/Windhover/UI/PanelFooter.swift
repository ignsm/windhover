import SwiftUI

enum PanelTab: String, CaseIterable {
    case screen, picture, steadiness

    var title: String { rawValue.capitalized }
}

struct PanelFooter: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var confirmsReset = false

    var body: some View {
        HStack(spacing: 8) {
            Button("Settings…") { open("settings") }
                .keyboardShortcut(",", modifiers: .command)
            Button("Diagnostics…") { open("diagnostics") }
            Spacer()
            Menu("More") {
                Button("Reset to Defaults…") { confirmsReset = true }
                Button("Quit Windhover") { NSApp.terminate(nil) }
            }
            .fixedSize()
        }
        .controlSize(.large)
        .confirmationDialog("Reset all settings?", isPresented: $confirmsReset) {
            Button("Reset", role: .destructive, action: model.resetToDefaults)
        } message: {
            Text("Size, stabilization tuning and shortcuts go back to their defaults.")
        }
    }

    private func open(_ id: String) {
        openWindow(id: id)
        NSApp.activate(ignoringOtherApps: true)
    }
}
