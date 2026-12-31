import Carbon.HIToolbox
import Foundation

enum HotKeyAction: UInt32, CaseIterable {
    case recentre = 1, zoomIn, zoomOut, toggleStabilization, emergencyStop

    /// All shortcuts use Control + Option + Command with this key.
    var keyCode: Int {
        switch self {
        case .recentre: kVK_ANSI_R
        case .zoomIn: kVK_UpArrow
        case .zoomOut: kVK_DownArrow
        case .toggleStabilization: kVK_ANSI_S
        case .emergencyStop: kVK_ANSI_Q
        }
    }

    var keyLabel: String {
        switch self {
        case .recentre: "⌃⌥⌘R"
        case .zoomIn: "⌃⌥⌘↑"
        case .zoomOut: "⌃⌥⌘↓"
        case .toggleStabilization: "⌃⌥⌘S"
        case .emergencyStop: "⌃⌥⌘Q"
        }
    }
}

/// System-wide shortcuts through Carbon hot keys, which need no Accessibility permission.
final class HotKeys {
    private static let signature: OSType = 0x4C_41_4E_43  // "LANC"
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    var onAction: ((HotKeyAction) -> Void)?

    func register() {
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

        let modifiers = UInt32(controlKey | optionKey | cmdKey)
        for action in HotKeyAction.allCases {
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: action.rawValue)
            if RegisterEventHotKey(UInt32(action.keyCode), modifiers, id, GetApplicationEventTarget(), 0,
                                   &reference) == noErr, let reference {
                references.append(reference)
            }
        }
    }

    func unregister() {
        references.forEach { UnregisterEventHotKey($0) }
        references = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}
