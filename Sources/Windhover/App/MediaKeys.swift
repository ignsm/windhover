import AppKit

final class MediaKeys {
    enum Key: Hashable {
        case volumeUp, volumeDown, mute, brightnessUp, brightnessDown
    }

    var onPress: ((Key, Bool) -> Bool)?
    private var held: Set<Key> = []
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isInstalled: Bool { tap != nil }

    static func key(data1: Int) -> (key: Key, isDown: Bool, isRepeat: Bool)? {
        let state = (data1 & 0xFF00) >> 8
        guard state == 0xA || state == 0xB else { return nil }
        let key: Key? = switch (data1 & 0xFFFF_0000) >> 16 {
        case 0: .volumeUp
        case 1: .volumeDown
        case 2: .brightnessUp
        case 3: .brightnessDown
        case 7: .mute
        default: nil
        }
        return key.map { ($0, state == 0xA, data1 & 1 == 1) }
    }

    @discardableResult
    func install() -> Bool {
        guard tap == nil else { return true }
        let systemDefined = CGEventMask(1) << 14
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let keys = Unmanaged<MediaKeys>.fromOpaque(context).takeUnretainedValue()
            return keys.handle(type: type, event: event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: systemDefined, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
        return true
    }

    func remove() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
        held = []
    }

    private func handle(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type.rawValue == 14, let nsEvent = NSEvent(cgEvent: event), nsEvent.subtype.rawValue == 8,
              let pressed = Self.key(data1: nsEvent.data1) else { return false }
        guard pressed.isDown else { return held.remove(pressed.key) != nil }
        let handled = onPress?(pressed.key, pressed.isRepeat) ?? false
        if handled { held.insert(pressed.key) } else { held.remove(pressed.key) }
        return handled
    }
}
