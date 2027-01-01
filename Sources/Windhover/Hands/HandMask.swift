import AppKit
import Metal
import os

final class HandMask {
    struct Cutout {
        var region: MTLTexture
        var person: MTLTexture
        var picture: SurfaceFrame
    }

    private let device: MTLDevice
    private let region: CanvasTexture
    private var people: [MTLTexture] = []
    private var front = 0
    private var lastHands = 0.0
    private static let holdSeconds = 0.5
    private let shown = OSAllocatedUnfairLock<Cutout?>(uncheckedState: nil)

    init?(device: MTLDevice) {
        guard let region = CanvasTexture(device: device, width: 320, height: 200) else { return nil }
        self.device = device
        self.region = region
    }

    var cutout: Cutout? { shown.withLockUnchecked { $0 } }

    func clear() {
        shown.withLockUnchecked { $0 = nil }
    }

    func draw(hands: [Hand], heightShare: Double, person: CVPixelBuffer?, picture: SurfaceFrame?, time: Double) {
        let near = hands.filter { $0.size >= HandGestures.smallestHand }
        guard !near.isEmpty || time - lastHands < Self.holdSeconds, let person, let picture,
              let mask = upload(person) else { return clear() }
        if !near.isEmpty {
            lastHands = time
            region.redraw { Self.draw(near, heightShare: heightShare, on: $0) }
        }
        let cutout = Cutout(region: region.texture, person: mask, picture: picture)
        shown.withLockUnchecked { $0 = cutout }
    }

    private func upload(_ person: CVPixelBuffer) -> MTLTexture? {
        let width = CVPixelBufferGetWidth(person), height = CVPixelBufferGetHeight(person)
        if people.first?.width != width || people.first?.height != height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: width,
                                                                      height: height, mipmapped: false)
            people = (0..<2).compactMap { _ in device.makeTexture(descriptor: descriptor) }
        }
        guard people.count == 2, CVPixelBufferLockBaseAddress(person, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(person, .readOnly) }
        guard let bytes = CVPixelBufferGetBaseAddress(person) else { return nil }
        front = 1 - front
        people[front].replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes,
                              bytesPerRow: CVPixelBufferGetBytesPerRow(person))
        return people[front]
    }

    private static func draw(_ hands: [Hand], heightShare: Double, on canvas: BitmapCanvas) {
        let scale = SIMD2(Double(canvas.width), Double(canvas.height) / max(heightShare, 1e-6))
        let context = canvas.context
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor(NSColor.white.cgColor)
        context.setFillColor(NSColor.white.cgColor)
        context.setShadow(offset: .zero, blur: 6, color: NSColor.white.cgColor)
        for hand in hands {
            func point(_ place: SIMD2<Double>) -> CGPoint { CGPoint(x: place.x * scale.x, y: place.y * scale.y) }
            let bases = hand.fingers.compactMap(\.first)
            context.setLineWidth(hand.size * scale.x * 0.6)
            for finger in hand.fingers where finger.count > 1 {
                context.addLines(between: finger.map(point))
                context.strokePath()
            }
            context.addLines(between: ([hand.wrist] + bases).map(point))
            context.closePath()
            context.drawPath(using: .fillStroke)
            let forearm = hand.wrist + (hand.wrist - (hand.fingers[2].first ?? hand.wrist)) * 4
            context.setLineWidth(hand.size * scale.x * 1.5)
            context.addLines(between: [point(hand.wrist), point(forearm)])
            context.strokePath()
        }
    }
}
