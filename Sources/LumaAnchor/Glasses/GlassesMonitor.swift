import Foundation
import IOKit
import IOKit.usb

/// Watches USB for the glasses and reports when they appear or go away.
final class GlassesMonitor {
    static let vendorID = 0x35CA
    /// Luma Ultra product IDs known to the SDK.
    static let productIDs: Set<Int> = [0x1101, 0x1104]

    /// Called on the main thread with the product ID, or nil when unplugged.
    var onChange: ((Int?) -> Void)?
    private(set) var productID: Int?

    private var port: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []

    func start() {
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOServiceMatchingCallback = { context, iterator in
            guard let context else { return }
            let monitor = Unmanaged<GlassesMonitor>.fromOpaque(context).takeUnretainedValue()
            monitor.drain(iterator)
            monitor.refresh()
        }
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            if IOServiceAddMatchingNotification(port, kind, Self.matching(), callback, context, &iterator) == KERN_SUCCESS {
                drain(iterator)
                iterators.append(iterator)
            }
        }
        refresh()
    }

    func stop() {
        iterators.forEach { IOObjectRelease($0) }
        iterators = []
        if let port { IONotificationPortDestroy(port) }
        port = nil
    }

    /// Product ID of the connected glasses, read straight from the USB registry.
    static func connectedProductID() -> Int? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching(), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var found: Int?
        while case let service = IOIteratorNext(iterator), service != 0 {
            if number("idVendor", of: service) == vendorID, let product = number("idProduct", of: service),
               productIDs.contains(product) {
                found = product
            }
            IOObjectRelease(service)
        }
        return found
    }

    /// USB device matching ignores a lone vendor ID, so match every USB device and filter by properties.
    private static func matching() -> CFDictionary {
        IOServiceMatching("IOUSBHostDevice")
    }

    private static func number(_ key: String, of service: io_service_t) -> Int? {
        let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)
        return (value?.takeRetainedValue() as? NSNumber)?.intValue
    }

    /// Notifications re-arm only after the iterator has been emptied.
    private func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }

    private func refresh() {
        let current = Self.connectedProductID()
        guard current != productID else { return }
        productID = current
        onChange?(current)
    }
}
