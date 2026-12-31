import SwiftUI

struct MenuPanel: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StatusLine(model: model)
            HStack {
                Button(action: model.toggleOutput) { Text(model.startTitle).frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .tint(model.phase == .idle ? Color.accentColor : Color.red)
                    .disabled(!model.canStart)
                Button(action: model.recentre) { Text("Recenter").frame(maxWidth: .infinity) }
                    .disabled(!model.canRecentre)
            }
            .controlSize(.large)
            if let problem = model.needsScreenPermission
                ? "Windhover needs the Screen Recording permission. Open Windhover to allow it." : model.lastError {
                Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Button("Open Windhover…") {
                    openWindow(id: "control")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 300)
    }
}
