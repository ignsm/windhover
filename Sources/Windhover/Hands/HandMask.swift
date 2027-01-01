import AppKit
import Metal
import QuartzCore
import os

final class HandMask {
    struct Cutout {
        var region: MTLTexture
        var person: MTLTexture
        var picture: MTLTexture
        var time: Double
    }

    private let device: MTLDevice
    private let region: CanvasTexture
    private let copies: MTLCommandQueue
    private var people: [MTLTexture] = []
    private var pictures: [MTLTexture] = []
    private var front = 0
    private var lastHands = 0.0
    private static let holdSeconds = 0.5
    private static let staleSeconds = 0.6
    private let shown = OSAllocatedUnfairLock<Cutout?>(uncheckedState: nil)

    init?(device: MTLDevice) {
        guard let region = CanvasTexture(device: device, width: 320, height: 200),
              let copies = device.makeCommandQueue() else { return nil }
        self.copies = copies
        self.device = device
        self.region = region
    }

    var cutout: Cutout? {
        shown.withLockUnchecked { $0 }.flatMap { CACurrentMediaTime() - $0.time < Self.staleSeconds ? $0 : nil }
    }

    func clear() {
        shown.withLockUnchecked { $0 = nil }
    }

    func draw(hands: [Hand], heightShare: Double, person: CVPixelBuffer?, picture: SurfaceFrame?, time: Double) {
        let near = hands.filter { $0.size >= HandGestures.smallestHand }
        front = 1 - front
        guard !near.isEmpty || time - lastHands < Self.holdSeconds, let person, let picture,
              let mask = upload(person), let copy = copy(picture.texture) else { return clear() }
        if !near.isEmpty {
            lastHands = time
            region.redraw { Self.draw(near, heightShare: heightShare, on: $0) }
        }
        let cutout = Cutout(region: region.texture, person: mask, picture: copy, time: time)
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
        people[front].replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes,
                              bytesPerRow: CVPixelBufferGetBytesPerRow(person))
        return people[front]
    }

    private func copy(_ picture: MTLTexture) -> MTLTexture? {
        if pictures.first?.width != picture.width || pictures.first?.height != picture.height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: picture.pixelFormat, width: picture.width,
                                                                      height: picture.height, mipmapped: false)
            pictures = (0..<2).compactMap { _ in device.makeTexture(descriptor: descriptor) }
        }
        guard pictures.count == 2, let commands = copies.makeCommandBuffer(),
              let blit = commands.makeBlitCommandEncoder() else { return nil }
        blit.copy(from: picture, to: pictures[front])
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        return pictures[front]
    }

    private static func draw(_ hands: [Hand], heightShare: Double, on canvas: BitmapCanvas) {
        let scale = SIMD2(Double(canvas.width), Double(canvas.height) / max(heightShare, 1e-6))
        let context = canvas.context
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let passes: [(shade: CGFloat, blur: CGFloat, finger: Double, forearm: Double)] = [(0.5, 6, 0.6, 1.5), (1, 0, 0.13, 0.5)]
        for pass in passes {
            let colour = NSColor(white: pass.shade, alpha: 1).cgColor
            context.setStrokeColor(colour)
            context.setFillColor(colour)
            context.setShadow(offset: .zero, blur: pass.blur, color: pass.blur > 0 ? colour : nil)
            for hand in hands {
                func point(_ place: SIMD2<Double>) -> CGPoint { CGPoint(x: place.x * scale.x, y: place.y * scale.y) }
                context.setLineWidth(hand.size * scale.x * pass.finger)
                for finger in hand.fingers where finger.count > 1 {
                    context.addLines(between: finger.map(point))
                    context.strokePath()
                }
                context.addLines(between: ([hand.wrist] + hand.fingers.compactMap(\.first)).map(point))
                context.closePath()
                context.drawPath(using: .fillStroke)
                let forearm = hand.wrist + (hand.wrist - (hand.fingers[2].first ?? hand.wrist)) * 4
                context.setLineWidth(hand.size * scale.x * pass.forearm)
                context.addLines(between: [point(hand.wrist), point(forearm)])
                context.strokePath()
            }
        }
    }
}
