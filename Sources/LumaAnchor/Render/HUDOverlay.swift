import AppKit
import Metal

/// Small head-locked text panel with live readings, shown inside the glasses.
final class HUDOverlay {
    static let size = (width: 860, height: 96)

    let texture: MTLTexture
    private let canvas: BitmapCanvas
    private let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .medium)

    init?(device: MTLDevice) {
        guard let canvas = BitmapCanvas(width: Self.size.width, height: Self.size.height),
              let texture = canvas.makeTexture(device: device) else { return nil }
        self.canvas = canvas
        self.texture = texture
    }

    /// Redraws the panel. Call from the main thread.
    func draw(lines: [String]) {
        canvas.clear()
        canvas.fill(CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height), NSColor(white: 0, alpha: 0.72))
        for (index, line) in lines.prefix(4).enumerated() {
            canvas.text(line, at: CGPoint(x: 14, y: 10 + index * 20), font: font)
        }
        canvas.upload(to: texture)
    }

    /// Draws one short message in large type, for a brief confirmation.
    func draw(message: String) {
        canvas.clear()
        canvas.fill(CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height), NSColor(white: 0, alpha: 0.72))
        canvas.text(message, at: CGPoint(x: 24, y: 30), font: .systemFont(ofSize: 28, weight: .medium))
        canvas.upload(to: texture)
    }
}
