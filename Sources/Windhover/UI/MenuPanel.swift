import SwiftUI

struct MenuPanel: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var confirmsReset = false

    var fixedHeight: CGFloat?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isWaitingForFirstConnection {
                ScrollView { NotConnectedView(problem: model.lastError).padding(24) }
                Divider()
                footer.padding(.horizontal, 24).padding(.vertical, 16)
            } else {
                top.padding(.horizontal, 24).padding(.vertical, 20)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        notices
                        ScreenSection(model: model)
                        Divider()
                        PictureSection(model: model)
                        Divider()
                        SteadinessSection(model: model)
                        Divider()
                        footer
                    }
                    .padding(24)
                }
                .scrollIndicators(.visible)
            }
        }
        .frame(width: 440)
        .frame(minHeight: 320, idealHeight: fixedHeight ?? 560, maxHeight: fixedHeight ?? .infinity)
        .animation(.easeInOut(duration: 0.25), value: isWaitingForFirstConnection)
    }

    private var isWaitingForFirstConnection: Bool {
        model.phase == .idle && !model.glassesConnected
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            HStack(spacing: 10) {
                Button(action: model.toggleOutput) {
                    Text(startTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(PanelButtonStyle(fill: model.phase == .idle ? .accentColor : .red))
                .disabled(model.phase == .idle && !model.glassesConnected)
                Button("Recenter  \(model.settings.shortcutLabel(for: .recentre))", action: model.recentre)
                    .buttonStyle(PanelButtonStyle())
                    .disabled(!model.isShowing || model.settings.trackingMode == .off)
            }
        }
    }

    @ViewBuilder private var notices: some View {
        if model.settings.voiceEnabled {
            VStack(alignment: .leading, spacing: 4) {
                Text("VOICE").font(.caption.weight(.semibold)).kerning(0.4).foregroundStyle(.secondary)
                Text(model.voiceProblem ?? (model.voiceHeard.isEmpty ? voiceIdleText
                        : "Heard: \(model.voiceHeard)"))
                    .foregroundStyle(model.voiceProblem == nil ? Color.primary : Color.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if model.phase == .idle, model.glassesConnected, !model.needsScreenPermission {
            Text("Start turns mirroring off and makes the glasses a separate display. Stop puts everything back.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if model.isShowing, !model.canRescueWindows {
            VStack(alignment: .leading, spacing: 10) {
                Text("A window that macOS opens on the glasses display is hidden behind the picture. "
                    + "With the Accessibility permission Windhover moves such windows back to the Mac display.")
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
        if model.settings.voiceEnabled || (model.phase == .idle && model.glassesConnected)
            || model.needsScreenPermission
            || model.lastError != nil
            || (model.isShowing && !model.canRescueWindows) {
            Divider()
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle).font(.title3.weight(.semibold))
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
            Text("Windhover needs the Screen Recording permission to show the desktop. Allow it in System "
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

    private var voiceIdleText: String {
        model.settings.voiceHoldToTalk
            ? "Hold \(model.settings.shortcutLabel(for: .talk)) and say a command."
            : "Listening. Nothing heard yet."
    }

    private var footer: some View {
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

    private var startTitle: String {
        switch model.phase {
        case .idle: "Start"
        case .starting: "Starting…"
        case .showing: "Stop"
        case .waitingForGlasses: "Stop waiting"
        }
    }

    private var statusTitle: String {
        switch model.phase {
        case .idle: model.glassesConnected ? "Luma Ultra connected" : "Glasses not connected"
        case .starting: "Starting…"
        case .showing: "Showing on Luma Ultra"
        case .waitingForGlasses: "Glasses unplugged"
        }
    }

    private var statusText: String {
        switch model.phase {
        case .idle: return model.glassesConnected ? "Ready to show the desktop" : "Plug the glasses into USB-C"
        case .starting: return "Setting up the displays"
        case .waitingForGlasses: return "The picture comes back when they return"
        case .showing:
            if model.settings.trackingMode == .sixDoF, !model.diagnostics.trackerStable {
                return "Still learning the room"
            }
            return model.settings.stabilizationEnabled ? "Stabilization on" : "Stabilization off"
        }
    }

    private func open(_ id: String) {
        openWindow(id: id)
        NSApp.activate(ignoringOtherApps: true)
    }
}
