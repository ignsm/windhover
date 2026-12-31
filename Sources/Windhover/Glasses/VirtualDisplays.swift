import CoreGraphics
import Foundation

final class VirtualDisplays {
    static let vendorID: UInt32 = 0x5748
    static let maximumCount = 2
    static var isAvailable: Bool { wh_virtual_displays_available() }

    private var displays: [Any] = []
    private(set) var ids: [CGDirectDisplayID] = []

    func create(count: Int, matching source: CGDirectDisplayID) async throws -> [CGDirectDisplayID] {
        removeAll()
        guard count > 0 else { return [] }
        let size = CGDisplayBounds(source).size
        let hiDPI = ScreenCapture.backingScale(of: source) > 1.5
        for index in 0..<min(count, Self.maximumCount) {
            guard let display = wh_virtual_display_create("Windhover \(index + 2)", Self.vendorID, UInt32(index + 1),
                                                          UInt32(size.width), UInt32(size.height), hiDPI) else {
                removeAll()
                throw DisplayError.extraScreensRefused
            }
            displays.append(display)
            ids.append(wh_virtual_display_id(display))
        }
        let created = ids
        for _ in 0..<30 {
            guard ids == created else { throw CancellationError() }
            if Set(created).isSubset(of: GlassesDisplay.onlineDisplays()) { return created }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard ids == created else { throw CancellationError() }
        removeAll()
        throw DisplayError.extraScreensRefused
    }

    func removeAll() {
        displays = []
        ids = []
    }
}
