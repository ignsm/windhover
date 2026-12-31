import AppKit
import Carbon.HIToolbox
import SwiftUI

struct ShortcutRow: View {
    let command: AppCommand
    @Bindable var model: AppModel
    @State private var monitor: Any?
    @State private var clash: AppCommand?

    var body: some View {
        LabeledContent(command.title) {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 8) {
                    Text(isRecording ? "Press the keys…" : model.settings.shortcutLabel(for: command))
                        .monospaced()
                        .foregroundStyle(isRecording ? .primary : .secondary)
                    Button(isRecording ? "Cancel" : "Change") { isRecording ? stop() : record() }
                        .controlSize(.small)
                }
                if let problem {
                    Text(problem).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .onDisappear(perform: stop)
        .onChange(of: model.recordingShortcut) { _, recording in
            if recording != command { removeMonitor() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stop()
        }
    }

    private var isRecording: Bool { model.recordingShortcut == command }

    private var problem: String? {
        if let clash { return "Already used for “\(clash.title)”" }
        return model.refusedShortcuts.contains(command) ? "Taken by another app" : nil
    }

    private func record() {
        clash = nil
        model.recordingShortcut = command
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                stop()
            } else if let combo = KeyCombo(event: event) {
                assign(combo)
            }
            return nil
        }
    }

    private func assign(_ combo: KeyCombo) {
        clash = AppCommand.withShortcut.first { $0 != command && model.settings.combo(for: $0) == combo }
        if clash == nil { model.settings.shortcuts[command.id] = combo }
        stop()
    }

    private func stop() {
        removeMonitor()
        if isRecording { model.recordingShortcut = nil }
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
