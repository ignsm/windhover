import AppKit
import CoreGraphics

enum DisplayError: LocalizedError {
    case glassesDisplayMissing
    case sourceDisplayMissing
    case stillMirrored
    case configurationFailed(CGError)
    case extraScreensRefused

    var errorDescription: String? {
        switch self {
        case .glassesDisplayMissing: "The glasses display is not connected."
        case .sourceDisplayMissing: "There is no other display to capture."
        case .stillMirrored:
            "The glasses mirror the Mac display. Turn mirroring off in System Settings → Displays, or allow Windhover to manage mirroring."
        case .extraScreensRefused: "macOS did not create the extra screens. Set Screens to 1 and start again."
        case .configurationFailed(let code): "macOS refused the display configuration (code \(code.rawValue))."
        }
    }
}

enum GlassesDisplay {
    static let vendorNumber: UInt32 = 3796

    static func onlineDisplays() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    static func find() -> CGDirectDisplayID? {
        onlineDisplays().first { CGDisplayVendorNumber($0) == vendorNumber }
    }

    static func sourceDisplay(excluding glasses: CGDirectDisplayID) -> CGDirectDisplayID? {
        let others = onlineDisplays().filter {
            $0 != glasses && CGDisplayVendorNumber($0) != VirtualDisplays.vendorID
        }
        return others.first { CGDisplayIsBuiltin($0) != 0 } ?? others.first
    }

    static func screen(for display: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display
        }
    }

    static func isMirrored(_ display: CGDirectDisplayID) -> Bool {
        CGDisplayIsInMirrorSet(display) != 0
    }

    static func nativeModes(of display: CGDirectDisplayID) -> [CGDisplayMode] {
        let modes = (CGDisplayCopyAllDisplayModes(display, nil) as? [CGDisplayMode] ?? [])
            .filter { $0.pixelWidth == $0.width && $0.pixelHeight == $0.height && $0.isUsableForDesktopGUI() }
        guard let largest = modes.map({ $0.width * $0.height }).max() else { return [] }
        var byRate: [Int: CGDisplayMode] = [:]
        for mode in modes where mode.width * mode.height == largest {
            byRate[Int(mode.refreshRate.rounded())] = mode
        }
        return byRate.keys.sorted().compactMap { byRate[$0] }
    }

    static func arrange(glasses: CGDirectDisplayID, source: CGDirectDisplayID, extras: [CGDirectDisplayID] = [],
                        manageMirroring: Bool) throws {
        if ([glasses, source] + extras).contains(where: isMirrored) {
            guard manageMirroring else { throw DisplayError.stillMirrored }
            try configure { configuration in
                for display in onlineDisplays() where CGDisplayMirrorsDisplay(display) != kCGNullDirectDisplay {
                    CGConfigureDisplayMirrorOfDisplay(configuration, display, kCGNullDirectDisplay)
                }
            }
        }
        let mode = nativeModes(of: glasses).last
        let bounds = CGDisplayBounds(source)
        try configure { configuration in
            if let mode { CGConfigureDisplayWithDisplayMode(configuration, glasses, mode, nil) }
            CGConfigureDisplayOrigin(configuration, source, 0, 0)
            for (index, extra) in extras.enumerated() {
                CGConfigureDisplayOrigin(configuration, extra, Int32(bounds.width) * Int32(ScreenArc.slot(ofScreen: index + 1)),
                                         0)
            }
            let rightEdge = bounds.width * (extras.isEmpty ? 1 : 2)
            CGConfigureDisplayOrigin(configuration, glasses, Int32(rightEdge), Int32(bounds.height))
        }
    }

    static func restore() {
        CGRestorePermanentDisplayConfiguration()
    }

    private static func configure(_ body: (CGDisplayConfigRef?) -> Void) throws {
        var configuration: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&configuration)
        guard begin == .success else { throw DisplayError.configurationFailed(begin) }
        body(configuration)
        let result = CGCompleteDisplayConfiguration(configuration, .forAppOnly)
        guard result == .success else { throw DisplayError.configurationFailed(result) }
    }
}
