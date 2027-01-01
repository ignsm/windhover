import AppKit
import Metal

final class HUDOverlay {
    static let size = (width: 860, height: 96)

    private let surface: CanvasTexture
    private let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .medium)

    init?(device: MTLDevice) {
        guard let surface = CanvasTexture(device: device, width: Self.size.width, height: Self.size.height) else {
            return nil
        }
        self.surface = surface
    }

    var texture: MTLTexture { surface.texture }

    func draw(lines: [String]) {
        redraw { canvas in
            for (index, line) in lines.prefix(4).enumerated() {
                canvas.text(line, at: CGPoint(x: 14, y: 10 + index * 20), font: font)
            }
        }
    }

    func draw(message: String) {
        redraw { $0.text(message, at: CGPoint(x: 24, y: 30), font: .systemFont(ofSize: 28, weight: .medium)) }
    }

    private func redraw(_ content: (BitmapCanvas) -> Void) {
        surface.redraw { canvas in
            canvas.fill(CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height), NSColor(white: 0, alpha: 0.72))
            content(canvas)
        }
    }
}
