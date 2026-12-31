import AppKit
import ApplicationServices

/// Brings windows back from the glasses display. While LumaAnchor draws there,
/// anything macOS places on that display is hidden behind the picture.
enum WindowRescue {
    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Opens the system request for the Accessibility permission, which moving other apps' windows needs.
    static func askPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    /// Moves every window whose centre lies in `glasses` onto `source`. Both are in global display coordinates.
    @discardableResult
    static func moveWindows(from glasses: CGRect, to source: CGRect) -> Int {
        guard isAllowed else { return 0 }
        var moved = 0
        let own = ProcessInfo.processInfo.processIdentifier
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != own {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement] else { continue }
            for window in windows where move(window, from: glasses, to: source) { moved += 1 }
        }
        return moved
    }

    private static func move(_ window: AXUIElement, from glasses: CGRect, to source: CGRect) -> Bool {
        guard var origin: CGPoint = read(window, kAXPositionAttribute, .cgPoint),
              var size: CGSize = read(window, kAXSizeAttribute, .cgSize),
              glasses.contains(CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)) else {
            return false
        }
        let inset = source.insetBy(dx: 40, dy: 40)
        size = CGSize(width: min(size.width, inset.width), height: min(size.height, inset.height))
        origin = CGPoint(x: inset.midX - size.width / 2, y: inset.midY - size.height / 2)
        if let value = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
        }
        return true
    }

    private static func read<T>(_ window: AXUIElement, _ attribute: String, _ type: AXValueType) -> T? {
        var reference: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, attribute as CFString, &reference) == .success,
              let reference, CFGetTypeID(reference) == AXValueGetTypeID() else { return nil }
        let result = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { result.deallocate() }
        // The type was checked above, so the cast cannot fail.
        guard AXValueGetValue(reference as! AXValue, type, result) else { return nil }
        return result.pointee
    }
}
