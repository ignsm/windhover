import Foundation
import os
import QuartzCore

final class RenderLoop: NSObject, CAMetalDisplayLinkDelegate {
    var pipeline = FramePipeline()
    var meter = FrameMeter()
    private let isLive = OSAllocatedUnfairLock(initialState: true)
    private let draw: (RenderLoop, CAMetalDisplayLink.Update) -> Void

    init(layer: CAMetalLayer, framesPerSecond: Float,
         draw: @escaping (RenderLoop, CAMetalDisplayLink.Update) -> Void) {
        self.draw = draw
        super.init()
        let thread = Thread { [self] in
            let link = CAMetalDisplayLink(metalLayer: layer)
            link.delegate = self
            link.preferredFrameLatency = 1
            link.preferredFrameRateRange = CAFrameRateRange(minimum: framesPerSecond, maximum: framesPerSecond,
                                                            preferred: framesPerSecond)
            link.add(to: .current, forMode: .default)
            while isLive.withLock({ $0 }) {
                RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
            }
            link.invalidate()
        }
        thread.name = "lumaanchor.render"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() {
        isLive.withLock { $0 = false }
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        guard isLive.withLock({ $0 }) else { return }
        draw(self, update)
    }
}
