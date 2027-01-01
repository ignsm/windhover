import AppKit
import Metal
import os

final class HandMask {
    private let mask: CanvasTexture
    private let hasHands = OSAllocatedUnfairLock(initialState: false)

    init?(device: MTLDevice) {
        guard let mask = CanvasTexture(device: device, width: 320, height: 200) else { return nil }
        self.mask = mask
    }

    var texture: MTLTexture? { hasHands.withLock { $0 } ? mask.texture : nil }

    func draw(hands: [Hand], heightShare: Double) {
        let near = hands.filter { $0.size >= HandGestures.smallestHand }
        hasHands.withLock { $0 = !near.isEmpty }
        mask.redraw { canvas in
            let scale = SIMD2(Double(canvas.width), Double(canvas.height) / max(heightShare, 1e-6))
            let context = canvas.context
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setStrokeColor(NSColor.white.cgColor)
            context.setFillColor(NSColor.white.cgColor)
            context.setShadow(offset: .zero, blur: 5, color: NSColor.white.cgColor)
            for hand in near {
                func point(_ place: SIMD2<Double>) -> CGPoint { CGPoint(x: place.x * scale.x, y: place.y * scale.y) }
                let bases = hand.fingers.compactMap(\.first)
                context.setLineWidth(hand.size * scale.x * 0.3)
                for finger in hand.fingers {
                    context.addLines(between: finger.map(point))
                    context.strokePath()
                }
                context.addLines(between: ([hand.wrist] + bases).map(point))
                context.closePath()
                context.drawPath(using: .fillStroke)
                let forearm = hand.wrist + (hand.wrist - (hand.fingers[2].first ?? hand.wrist)) * 1.6
                context.setLineWidth(hand.size * scale.x * 0.62)
                context.addLines(between: [point(hand.wrist), point(forearm)])
                context.strokePath()
            }
        }
    }
}
