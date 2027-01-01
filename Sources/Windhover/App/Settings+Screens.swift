import CoreGraphics

extension Settings {
    struct DisplayPlan: Equatable {
        var slots: [Int]
        var isSeparate: Bool
    }

    var isSeparate: Bool { mainScreen == .separate && VirtualDisplays.isAvailable }

    var separateShare: Double {
        get { SeparateScreen.share(forZoom: zoom) }
        set { zoom = newValue }
    }

    var displayPlan: DisplayPlan { DisplayPlan(slots: screenSlots, isSeparate: isSeparate) }
}
