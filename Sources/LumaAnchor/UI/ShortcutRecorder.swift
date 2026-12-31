import AppKit
import SwiftUI

/// Row that shows a shortcut and lets the user record a new one.
struct ShortcutRow: View {
    let action: HotKeyAction
    @Bindable var model: AppModel
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        LabeledContent(action.title) {
            HStack(spacing: 8) {
                Text(isRecording ? "Press the keys…" : model.settings.combo(for: action).label)
                    .monospaced()
                    .foregroundStyle(isRecording ? .primary : .secondary)
                Button(isRecording ? "Cancel" : "Change") { isRecording ? stop() : record() }
                    .controlSize(.small)
            }
        }
        .onDisappear(perform: stop)
    }

    private func record() {
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {  // Escape cancels
                stop()
            } else if let combo = KeyCombo(event: event) {
                model.settings.shortcuts[action.id] = combo
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
    }
}
