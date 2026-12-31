import AppKit
import Carbon.HIToolbox

/// A key with modifiers, as stored in the settings and registered as a global hot key.
struct KeyCombo: Codable, Equatable {
    var keyCode: Int
    /// `NSEvent.ModifierFlags` limited to Control, Option, Shift and Command.
    var modifiers: UInt
    var label: String

    static let allowedModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    init(keyCode: Int, modifiers: NSEvent.ModifierFlags, keyName: String) {
        let flags = modifiers.intersection(Self.allowedModifiers)
        self.keyCode = keyCode
        self.modifiers = flags.rawValue
        var symbols = ""
        if flags.contains(.control) { symbols += "⌃" }
        if flags.contains(.option) { symbols += "⌥" }
        if flags.contains(.shift) { symbols += "⇧" }
        if flags.contains(.command) { symbols += "⌘" }
        label = symbols + keyName
    }

    /// Builds a combo from a key press. A function key may stand alone; any other key
    /// needs Control, Option or Command, or it would be taken away from every other app.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(Self.allowedModifiers)
        let code = Int(event.keyCode)
        let isFunctionKey = Self.specialKeys[code]?.hasPrefix("F") == true
        guard isFunctionKey || !flags.intersection([.control, .option, .command]).isEmpty else { return nil }
        let name = Self.specialKeys[code] ?? event.charactersIgnoringModifiers?.uppercased() ?? "?"
        self.init(keyCode: code, modifiers: flags, keyName: name)
    }

    var carbonModifiers: UInt32 {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        var result = 0
        if flags.contains(.control) { result |= controlKey }
        if flags.contains(.option) { result |= optionKey }
        if flags.contains(.shift) { result |= shiftKey }
        if flags.contains(.command) { result |= cmdKey }
        return UInt32(result)
    }

    private static let specialKeys: [Int: String] = [
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_Space: "Space",
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4",
        kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11",
        kVK_F12: "F12",
    ]
}
