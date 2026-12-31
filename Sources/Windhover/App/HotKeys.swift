import AppKit
import Carbon.HIToolbox

extension AppCommand {
    static let withShortcut = allCases.filter { ![.start, .startRecording, .stopRecording].contains($0) }

    var defaultCombo: KeyCombo? {
        let modifiers: NSEvent.ModifierFlags = [.control, .option, .command]
        switch self {
        case .recentre: return KeyCombo(keyCode: kVK_ANSI_R, modifiers: modifiers, keyName: "R")
        case .zoomIn: return KeyCombo(keyCode: kVK_UpArrow, modifiers: modifiers, keyName: "↑")
        case .zoomOut: return KeyCombo(keyCode: kVK_DownArrow, modifiers: modifiers, keyName: "↓")
        case .toggleStabilization: return KeyCombo(keyCode: kVK_ANSI_S, modifiers: modifiers, keyName: "S")
        case .stop: return KeyCombo(keyCode: kVK_ANSI_Q, modifiers: modifiers, keyName: "Q")
        case .toggleMagnifier: return KeyCombo(keyCode: kVK_ANSI_M, modifiers: modifiers, keyName: "M")
        case .talk: return KeyCombo(keyCode: kVK_Space, modifiers: modifiers, keyName: "Space")
        case .screenshot: return KeyCombo(keyCode: kVK_ANSI_P, modifiers: modifiers, keyName: "P")
        case .toggleRecording: return KeyCombo(keyCode: kVK_ANSI_V, modifiers: modifiers, keyName: "V")
        case .start, .startRecording, .stopRecording: return nil
        }
    }
}

final class HotKeys {
    private static let signature: OSType = 0x4C_41_4E_43
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    var onPress: ((AppCommand) -> Void)?
    var onRelease: ((AppCommand) -> Void)?

    @discardableResult
    func register(_ combos: [AppCommand: KeyCombo]) -> Set<AppCommand> {
        installHandler()
        references.forEach { UnregisterEventHotKey($0) }
        references = []
        var refused: Set<AppCommand> = []
        for (command, combo) in combos {
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: command.rawValue)
            let status = RegisterEventHotKey(UInt32(combo.keyCode), combo.carbonModifiers, id,
                                             GetApplicationEventTarget(), 0, &reference)
            if status == noErr, let reference {
                references.append(reference)
            } else {
                refused.insert(command)
            }
        }
        return refused
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return noErr }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            if let command = AppCommand(rawValue: id.id) {
                let keys = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
                let released = GetEventKind(event) == UInt32(kEventHotKeyReleased)
                DispatchQueue.main.async { released ? keys.onRelease?(command) : keys.onPress?(command) }
            }
            return noErr
        }, 2, &spec, context, &handler)
    }
}
