import AppKit
import CoreGraphics

enum DisplayError: LocalizedError {
    case glassesDisplayMissing
    case sourceDisplayMissing
    case stillMirrored
    case configurationFailed(CGError)

    var errorDescription: String? {
        switch self {
        case .glassesDisplayMissing: "The glasses display is not connected."
        case .sourceDisplayMissing: "There is no other display to capture."
        case .stillMirrored:
            "The glasses mirror the Mac display. Turn mirroring off in System Settings → Displays, or allow LumaAnchor to manage mirroring."
        case .configurationFailed(let code): "macOS refused the display configuration (code \(code.rawValue))."
        }
    }
}

/// Finds the glasses among the displays and arranges them next to the Mac
/// display for the time the app is showing. All changes are made for this app
/// only, so macOS puts everything back when the app stops or quits.
enum GlassesDisplay {
    /// EDID vendor number reported by VITURE glasses.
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

    /// The display to capture: the built-in one, else any display that is not the glasses.
    static func sourceDisplay(excluding glasses: CGDirectDisplayID) -> CGDirectDisplayID? {
        let others = onlineDisplays().filter { $0 != glasses }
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

    /// Unscaled modes of the glasses panel at its largest size, one per refresh rate.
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

    static func refreshRates(of display: CGDirectDisplayID) -> [Int] {
        nativeModes(of: display).map { Int($0.refreshRate.rounded()) }.filter { $0 > 0 }
    }

    /// Puts the glasses beside the source display at their native resolution.
    /// `refreshRate` 0 picks the highest rate the glasses offer.
    static func arrange(glasses: CGDirectDisplayID, source: CGDirectDisplayID, refreshRate: Int,
                        manageMirroring: Bool) throws {
        if isMirrored(glasses) || isMirrored(source) {
            guard manageMirroring else { throw DisplayError.stillMirrored }
            try configure { configuration in
                for display in onlineDisplays() where CGDisplayMirrorsDisplay(display) != kCGNullDirectDisplay {
                    CGConfigureDisplayMirrorOfDisplay(configuration, display, kCGNullDirectDisplay)
                }
            }
        }
        let modes = nativeModes(of: glasses)
        let mode = modes.first { Int($0.refreshRate.rounded()) == refreshRate } ?? modes.last
        // The glasses display touches the source only at its bottom-right corner,
        // so the pointer cannot slide off the desktop onto a display nobody sees.
        let bounds = CGDisplayBounds(source)
        try configure { configuration in
            if let mode { CGConfigureDisplayWithDisplayMode(configuration, glasses, mode, nil) }
            CGConfigureDisplayOrigin(configuration, source, 0, 0)
            CGConfigureDisplayOrigin(configuration, glasses, Int32(bounds.width), Int32(bounds.height))
        }
    }

    /// Returns the displays to the arrangement saved in System Settings.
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
