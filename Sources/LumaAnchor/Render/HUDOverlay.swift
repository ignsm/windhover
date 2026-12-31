import AppKit
import Metal
import os

final class HUDOverlay {
    static let size = (width: 860, height: 96)

    private let textures: [MTLTexture]
    private let front = OSAllocatedUnfairLock(initialState: 0)
    private let canvas: BitmapCanvas
    private let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .medium)

    init?(device: MTLDevice) {
        guard let canvas = BitmapCanvas(width: Self.size.width, height: Self.size.height),
              let first = canvas.makeTexture(device: device),
              let second = canvas.makeTexture(device: device) else { return nil }
        self.canvas = canvas
        textures = [first, second]
    }

    var texture: MTLTexture { textures[front.withLock { $0 }] }

    func draw(lines: [String]) {
        redraw {
            for (index, line) in lines.prefix(4).enumerated() {
                canvas.text(line, at: CGPoint(x: 14, y: 10 + index * 20), font: font)
            }
        }
    }

    func draw(message: String) {
        redraw { canvas.text(message, at: CGPoint(x: 24, y: 30), font: .systemFont(ofSize: 28, weight: .medium)) }
    }

    private func redraw(_ content: () -> Void) {
        canvas.clear()
        canvas.fill(CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height), NSColor(white: 0, alpha: 0.72))
        content()
        let back = 1 - front.withLock { $0 }
        canvas.upload(to: textures[back])
        front.withLock { $0 = back }
    }
}
