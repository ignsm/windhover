import CoreGraphics

extension AppModel {
    func displayPlan(glasses: CGDirectDisplayID, mac: CGDirectDisplayID) -> VirtualDisplays.Plan {
        let extras = arrangedPlan.slots.count - 1
        guard arrangedPlan.isSeparate else {
            return VirtualDisplays.Plan(sizes: [CGDisplayBounds(mac).size],
                                        hiDPI: ScreenCapture.backingScale(of: mac) > 1.5, hasMain: false, extras: extras)
        }
        return VirtualDisplays.Plan(sizes: SeparateScreen.sizes(panel: panelSize(of: glasses)), hiDPI: false,
                                    hasMain: true, extras: extras)
    }

    func arrangeDisplays(glasses: CGDirectDisplayID, mac: CGDirectDisplayID) throws {
        guard arrangedPlan.isSeparate else {
            try GlassesDisplay.arrange(glasses: glasses, source: mac, extras: virtualDisplays.ids,
                                       slots: arrangedPlan.slots, manageMirroring: settings.manageMirroring)
            return
        }
        let size = SeparateScreen.size(share: settings.separateResolution, panel: panelSize(of: glasses))
        try GlassesDisplay.arrange(glasses: glasses, mac: mac, row: virtualDisplays.all, slots: arrangedPlan.slots,
                                   size: size, manageMirroring: settings.manageMirroring)
    }

    func resizeSeparateScreens() async {
        guard let glasses = GlassesDisplay.find(),
              let mac = GlassesDisplay.sourceDisplay(excluding: glasses) else { return }
        do {
            try arrangeDisplays(glasses: glasses, mac: mac)
            try? await Task.sleep(for: .milliseconds(300))
            for capture in [capture].compactMap({ $0 }) + extraCaptures where capture.isRunning {
                try await capture.restart()
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func panelSize(of glasses: CGDirectDisplayID) -> CGSize {
        guard let mode = GlassesDisplay.nativeModes(of: glasses).last else { return SeparateScreen.panel }
        return CGSize(width: mode.pixelWidth, height: mode.pixelHeight)
    }
}
