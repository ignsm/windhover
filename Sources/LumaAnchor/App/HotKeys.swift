import AppKit
import Carbon.HIToolbox

enum HotKeyAction: UInt32, CaseIterable, Identifiable {
    case recentre = 1, zoomIn, zoomOut, toggleStabilization, emergencyStop, toggleMagnifier

    var id: String { String(rawValue) }

    var title: String {
        switch self {
        case .recentre: "Recenter"
        case .zoomIn: "Larger"
        case .zoomOut: "Smaller"
        case .toggleStabilization: "Stabilization on or off"
        case .emergencyStop: "Stop showing at once"
        case .toggleMagnifier: "Magnifier on or off"
        }
    }

    var defaultCombo: KeyCombo {
        let modifiers: NSEvent.ModifierFlags = [.control, .option, .command]
        switch self {
        case .recentre: return KeyCombo(keyCode: kVK_ANSI_R, modifiers: modifiers, keyName: "R")
        case .zoomIn: return KeyCombo(keyCode: kVK_UpArrow, modifiers: modifiers, keyName: "↑")
        case .zoomOut: return KeyCombo(keyCode: kVK_DownArrow, modifiers: modifiers, keyName: "↓")
        case .toggleStabilization: return KeyCombo(keyCode: kVK_ANSI_S, modifiers: modifiers, keyName: "S")
        case .emergencyStop: return KeyCombo(keyCode: kVK_ANSI_Q, modifiers: modifiers, keyName: "Q")
        case .toggleMagnifier: return KeyCombo(keyCode: kVK_ANSI_M, modifiers: modifiers, keyName: "M")
        }
    }
}

/// System-wide shortcuts through Carbon hot keys, which need no Accessibility permission.
final class HotKeys {
    private static let signature: OSType = 0x4C_41_4E_43  // "LANC"
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    var onAction: ((HotKeyAction) -> Void)?

    /// Registers the given combos, replacing any registered before.
    func register(_ combos: [HotKeyAction: KeyCombo]) {
        installHandler()
        references.forEach { UnregisterEventHotKey($0) }
        references = []
        for (action, combo) in combos {
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: action.rawValue)
            if RegisterEventHotKey(UInt32(combo.keyCode), combo.carbonModifiers, id, GetApplicationEventTarget(), 0,
                                   &reference) == noErr, let reference {
                references.append(reference)
            }
        }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return noErr }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            if let action = HotKeyAction(rawValue: id.id) {
                let keys = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
                DispatchQueue.main.async { keys.onAction?(action) }
            }
            return noErr
        }, 1, &spec, context, &handler)
    }
}
