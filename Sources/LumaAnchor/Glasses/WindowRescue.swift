import AppKit
import ApplicationServices
import os

enum WindowRescue {
    private static let queue = DispatchQueue(label: "lumaanchor.windows", qos: .utility)
    private static let isBusy = OSAllocatedUnfairLock(initialState: false)

    static var isAllowed: Bool { AXIsProcessTrusted() }

    static func askPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    static func moveWindows(from glasses: CGRect, to source: CGRect) {
        guard isAllowed, !isBusy.withLock({ $0 }) else { return }
        isBusy.withLock { $0 = true }
        let own = ProcessInfo.processInfo.processIdentifier
        let others = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != own }
            .map(\.processIdentifier)
        queue.async {
            defer { isBusy.withLock { $0 = false } }
            for process in others {
                let app = AXUIElementCreateApplication(process)
                AXUIElementSetMessagingTimeout(app, 0.25)
                var value: CFTypeRef?
                guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
                      let windows = value as? [AXUIElement] else { continue }
                for window in windows { move(window, from: glasses, to: source) }
            }
        }
    }

    private static func move(_ window: AXUIElement, from glasses: CGRect, to source: CGRect) {
        guard var origin: CGPoint = read(window, kAXPositionAttribute, .cgPoint),
              var size: CGSize = read(window, kAXSizeAttribute, .cgSize),
              glasses.contains(CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)) else {
            return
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
    }

    private static func read<T>(_ window: AXUIElement, _ attribute: String, _ type: AXValueType) -> T? {
        var reference: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, attribute as CFString, &reference) == .success,
              let reference, CFGetTypeID(reference) == AXValueGetTypeID() else { return nil }
        let result = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { result.deallocate() }
        guard AXValueGetValue(reference as! AXValue, type, result) else { return nil }
        return result.pointee
    }
}
