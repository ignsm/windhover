import AppKit
import Metal
import os

final class HandsLayer {
    struct Level: Equatable {
        var kind: GlassesLevel
        var value: Int
        var maximum: Int
    }

    static let barSize = (width: 84, height: 340)

    private let mask: CanvasTexture
    private let bar: CanvasTexture
    private let shown = OSAllocatedUnfairLock<(level: Level?, hasHands: Bool)>(initialState: (nil, false))

    init?(device: MTLDevice) {
        guard let mask = CanvasTexture(device: device, width: 320, height: 200),
              let bar = CanvasTexture(device: device, width: Self.barSize.width, height: Self.barSize.height) else {
            return nil
        }
        self.mask = mask
        self.bar = bar
    }

    var maskTexture: MTLTexture? { shown.withLock { $0.hasHands } ? mask.texture : nil }

    func levelTexture(displayWidth: Int, displayHeight: Int) -> (texture: MTLTexture, origin: SIMD2<Float>)? {
        guard let level = shown.withLock({ $0.level }) else { return nil }
        let inset = 56
        let x = level.kind == .brightness ? inset : displayWidth - inset - Self.barSize.width
        return (bar.texture, SIMD2(Float(x), Float((displayHeight - Self.barSize.height) / 2)))
    }

    func show(_ level: Level?) {
        if let level { bar.redraw { Self.draw(level, on: $0) } }
        shown.withLock { $0.level = level }
    }

    func draw(hands: [Hand], heightShare: Double) {
        let near = hands.filter { $0.size >= HandGestures.smallestHand }
        shown.withLock { $0.hasHands = !near.isEmpty }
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

    private static func draw(_ level: Level, on canvas: BitmapCanvas) {
        let bounds = CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height)
        let context = canvas.context
        context.setFillColor(NSColor(white: 0, alpha: 0.72).cgColor)
        context.addPath(CGPath(roundedRect: bounds, cornerWidth: 22, cornerHeight: 22, transform: nil))
        context.fillPath()
        let track = CGRect(x: bounds.midX - 7, y: 64, width: 14, height: bounds.height - 128)
        context.setFillColor(NSColor(white: 1, alpha: 0.22).cgColor)
        context.addPath(CGPath(roundedRect: track, cornerWidth: 7, cornerHeight: 7, transform: nil))
        context.fillPath()
        let share = CGFloat(level.value) / CGFloat(max(level.maximum, 1))
        let filled = CGRect(x: track.minX, y: track.maxY - track.height * share, width: track.width,
                            height: track.height * share)
        context.setFillColor(NSColor.white.cgColor)
        context.addPath(CGPath(roundedRect: filled, cornerWidth: 7, cornerHeight: 7, transform: nil))
        context.fillPath()
        let symbol = level.kind == .brightness ? "sun.max.fill" : (level.value == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
        let setup = NSImage.SymbolConfiguration(pointSize: 24, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(setup) {
            canvas.draw {
                image.draw(in: CGRect(x: bounds.midX - image.size.width / 2, y: 18, width: image.size.width,
                                      height: image.size.height))
            }
        }
        let number = "\(level.value)" as NSString
        let font = NSFont.monospacedDigitSystemFont(ofSize: 22, weight: .medium)
        let width = number.size(withAttributes: [.font: font]).width
        canvas.text(number as String, at: CGPoint(x: bounds.midX - width / 2, y: bounds.height - 46), font: font)
    }
}
