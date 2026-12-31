import SwiftUI

/// Control panel, shown in the main window and from the menu bar icon.
struct MenuPanel: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var confirmsReset = false

    /// Height of the panel; nil lets the window decide and the user resize it.
    var fixedHeight: CGFloat?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top.padding(24)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenSection(model: model)
                    Divider()
                    PictureSection(model: model)
                    Divider()
                    SteadinessSection(model: model)
                }
                .padding(24)
            }
            .scrollIndicators(.visible)
            Divider()
            footer.padding(.horizontal, 24).padding(.vertical, 16)
        }
        .frame(width: 440)
        .frame(minHeight: 320, idealHeight: fixedHeight ?? 560, maxHeight: fixedHeight ?? .infinity)
    }

    /// Status, Start and Recenter stay in place while the settings scroll.
    private var top: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            HStack(spacing: 8) {
                Button(action: model.toggleOutput) {
                    Text(startTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(model.phase == .idle ? .accentColor : .red)
                .disabled(model.phase == .idle && !model.glassesConnected)
                Button("Recenter  \(model.settings.combo(for: .recentre).label)", action: model.recentre)
                    .disabled(!model.isShowing || model.settings.trackingMode == .off)
                    .help(model.settings.combo(for: .recentre).label)
            }
            .controlSize(.large)

            if model.phase == .idle, model.glassesConnected, !model.needsScreenPermission {
                Text("Start turns mirroring off and puts the glasses to the right of the Mac display. "
                    + "Stop puts everything back.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.isShowing, !model.canRescueWindows {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A window that macOS opens on the glasses display is hidden behind the picture. "
                        + "With the Accessibility permission LumaAnchor moves such windows back to the Mac display.")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Allow…", action: model.allowWindowRescue)
                }
            }
            if model.needsScreenPermission {
                permissionNotice
            }
            if let error = model.lastError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("LumaAnchor").font(.headline)
                Text(statusText).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if model.isShowing {
                Text(String(format: "%.0f fps", model.diagnostics.framesPerSecond))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var permissionNotice: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LumaAnchor needs the Screen Recording permission to show the desktop. Allow it in System "
                + "Settings, then relaunch: macOS applies the permission only to a newly started app.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Open System Settings") {
                    let link = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                    if let url = URL(string: link) { NSWorkspace.shared.open(url) }
                }
                Button("Relaunch", action: model.relaunch)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button("Settings…") { open("settings") }
                    .keyboardShortcut(",", modifiers: .command)
                Button("Diagnostics…") { open("diagnostics") }
                Spacer()
            }
            HStack(spacing: 8) {
                Button("Reset to Defaults…") { confirmsReset = true }
                    .confirmationDialog("Reset all settings?", isPresented: $confirmsReset) {
                        Button("Reset", role: .destructive, action: model.resetToDefaults)
                    } message: {
                        Text("Size, stabilization tuning and shortcuts go back to their defaults.")
                    }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
    }

    private var startTitle: String {
        switch model.phase {
        case .idle: "Start"
        case .starting: "Starting…"
        case .showing: "Stop"
        case .waitingForGlasses: "Stop waiting"
        }
    }

    private var statusText: String {
        switch model.phase {
        case .waitingForGlasses: return "Glasses unplugged. The picture comes back when they return."
        case .starting: return "Starting…"
        case .showing:
            if model.settings.trackingMode == .sixDoF, !model.diagnostics.trackerStable {
                return "Showing · still learning the room"
            }
            return model.settings.stabilizationEnabled ? "Showing" : "Showing · stabilization off"
        case .idle: return model.glassesConnected ? "Luma Ultra connected" : "Glasses not connected"
        }
    }

    private func open(_ id: String) {
        openWindow(id: id)
        NSApp.activate(ignoringOtherApps: true)
    }
}
