import SwiftUI

struct ControlWindow: View {
    @Bindable var model: AppModel
    @AppStorage("pane") private var pane = Pane.screen

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: Binding(get: { pane }, set: { pane = $0 ?? pane })) { pane in
                Label(pane.title, systemImage: pane.symbol).tag(pane)
            }
            .safeAreaInset(edge: .bottom) {
                StatusLine(model: model).padding(.horizontal, 16).padding(.vertical, 12)
            }
            .navigationSplitViewColumnWidth(200)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .navigationTitle(pane.title)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button("Recenter", action: model.recentre)
                            .disabled(!model.canRecentre)
                            .help("Put the main screen in front of you  \(model.settings.shortcutLabel(for: .recentre))")
                        Button(model.startTitle, action: model.toggleOutput)
                            .buttonStyle(.borderedProminent)
                            .tint(model.phase == .idle ? Color.accentColor : Color.red)
                            .disabled(!model.canStart)
                    }
                }
        }
        .frame(minWidth: 740, minHeight: 520)
    }

    @ViewBuilder private var detail: some View {
        if pane.needsGlasses, model.phase == .idle, !model.glassesConnected {
            ScrollView { NotConnectedView(problem: model.lastError).padding(32) }
        } else {
            Form {
                NoticesSection(model: model, showsStartHint: pane == .screen)
                switch pane {
                case .screen: ScreenPane(model: model)
                case .picture: PicturePane(model: model)
                case .steadiness: SteadinessPane(model: model)
                case .room: RoomPane(model: model)
                case .hands: HandsPane(model: model)
                case .general: GeneralPane(model: model)
                case .shortcuts: ShortcutsPane(model: model)
                case .voice: VoiceSection(model: model)
                case .expert: ExpertSettings(model: model)
                case .diagnostics: DiagnosticsView(model: model)
                }
            }
            .formStyle(.grouped)
        }
    }
}

struct NoticesSection: View {
    let model: AppModel
    let showsStartHint: Bool

    var body: some View {
        if model.needsScreenPermission {
            Section {
                Text("Windhover needs the Screen Recording permission to show the desktop. Allow it in System "
                    + "Settings, then relaunch: macOS applies the permission only to a newly started app.")
                HStack {
                    Button("Open System Settings") {
                        let link = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
                    }
                    Button("Relaunch", action: model.relaunch)
                }
            }
        }
        if model.isShowing, !model.canRescueWindows {
            Section {
                Text("A window that macOS opens on the glasses display is hidden behind the picture. "
                    + "With the Accessibility permission Windhover moves such windows back to the Mac display.")
                Button("Allow…", action: model.allowWindowRescue)
            }
        }
        if let error = model.lastError {
            Section { Text(error).foregroundStyle(.red) }
        }
        if showsStartHint, model.phase == .idle, !model.needsScreenPermission {
            Section {
                Text("Start turns mirroring off and makes the glasses a separate display. Stop puts everything back.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct ShortcutsPane: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            ForEach(AppCommand.withShortcut) { ShortcutRow(command: $0, model: model) }
        } footer: {
            Text("Press Change, then the keys. A function key works alone; other keys need ⌃, ⌥ or ⌘.")
        }
        Section {
            Toggle(isOn: $model.settings.glassesKeys) {
                Text("Volume and brightness keys control the glasses")
                Text("While showing. Volume keys act on the glasses only when sound plays through them.")
            }
            if model.settings.glassesKeys, !model.canRescueWindows {
                LabeledContent("Needs the Accessibility permission") {
                    Button("Allow…", action: model.allowWindowRescue)
                }
            }
        } footer: {
            Text("Works when the screen is fixed in the room.")
        }
    }
}
