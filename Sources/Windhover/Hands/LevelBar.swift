import AppKit
import Metal
import os

final class LevelBar {
    struct Level: Equatable {
        var kind: GlassesLevel
        var value: Int
        var maximum: Int
    }

    static let size = (width: 84, height: 340)

    private let bar: CanvasTexture
    private let shown = OSAllocatedUnfairLock<Level?>(initialState: nil)

    init?(device: MTLDevice) {
        guard let bar = CanvasTexture(device: device, width: Self.size.width, height: Self.size.height) else {
            return nil
        }
        self.bar = bar
    }

    func texture(displayWidth: Int, displayHeight: Int) -> (texture: MTLTexture, origin: SIMD2<Float>)? {
        guard let level = shown.withLock({ $0 }) else { return nil }
        let inset = 56
        let x = level.kind == .brightness ? inset : displayWidth - inset - Self.size.width
        return (bar.texture, SIMD2(Float(x), Float((displayHeight - Self.size.height) / 2)))
    }

    func show(_ level: Level?) {
        if let level { bar.redraw { Self.draw(level, on: $0) } }
        shown.withLock { $0 = level }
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
