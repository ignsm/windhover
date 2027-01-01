import CoreGraphics

extension Settings {
    struct DisplayPlan: Equatable {
        var slots: [Int]
        var isSeparate: Bool
    }

    struct CapturePlan: Equatable {
        var isDesktop: Bool
        var nativeScale: Bool
        var showCursor: Bool
    }

    var capturePlan: CapturePlan {
        let nativeScale: Bool
        switch captureScale {
        case .auto: nativeScale = abs(effectiveZoom - 1) > 0.02
        case .points: nativeScale = false
        case .native: nativeScale = true
        }
        return CapturePlan(isDesktop: content == .desktop, nativeScale: nativeScale, showCursor: showCursor)
    }

    var isSeparate: Bool { mainScreen == .separate && VirtualDisplays.isAvailable }

    var displayPlan: DisplayPlan { DisplayPlan(slots: screenSlots, isSeparate: isSeparate) }

    var pictureScale: Double { isSeparate ? effectiveZoom / separateResolution : effectiveZoom }
}
