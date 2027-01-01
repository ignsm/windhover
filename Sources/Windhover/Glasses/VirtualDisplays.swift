import CoreGraphics
import Foundation

final class VirtualDisplays {
    struct Plan {
        var sizes: [CGSize]
        var hiDPI: Bool
        var hasMain: Bool
        var extras: Int
    }

    static let vendorID: UInt32 = 0x5748
    static let maximumCount = 2
    static var isAvailable: Bool { wh_virtual_displays_available() }

    private var displays: [Any] = []
    private(set) var ids: [CGDirectDisplayID] = []
    private(set) var mainID: CGDirectDisplayID?

    func create(_ plan: Plan) async throws {
        removeAll()
        let extras = min(plan.extras, Self.maximumCount)
        guard plan.hasMain || extras > 0 else { return }
        if plan.hasMain { mainID = try add(name: "Windhover", serial: 9, plan: plan) }
        for index in 0..<extras {
            ids.append(try add(name: "Windhover \(index + 2)", serial: UInt32(index + 1), plan: plan))
        }
        let created = all
        for _ in 0..<30 {
            guard all == created else { throw CancellationError() }
            if Set(created).isSubset(of: GlassesDisplay.onlineDisplays()) { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard all == created else { throw CancellationError() }
        removeAll()
        throw DisplayError.extraScreensRefused
    }

    var all: [CGDirectDisplayID] { [mainID].compactMap { $0 } + ids }

    func removeAll() {
        displays = []
        ids = []
        mainID = nil
    }

    private func add(name: String, serial: UInt32, plan: Plan) throws -> CGDirectDisplayID {
        let sizes = plan.sizes.map { NSValue(size: $0) }
        guard let display = wh_virtual_display_create(name, Self.vendorID, serial, sizes, plan.hiDPI) else {
            removeAll()
            throw DisplayError.extraScreensRefused
        }
        displays.append(display)
        return wh_virtual_display_id(display)
    }
}
