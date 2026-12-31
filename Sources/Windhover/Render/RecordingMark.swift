import AppKit
import Metal

enum RecordingMark {
    static func makeTexture(device: MTLDevice) -> MTLTexture? {
        guard let canvas = BitmapCanvas(width: 20, height: 20) else { return nil }
        canvas.clear()
        canvas.context.setFillColor(NSColor.systemRed.cgColor)
        canvas.context.fillEllipse(in: CGRect(x: 2, y: 2, width: 16, height: 16))
        return canvas.makeTexture(device: device)
    }
}
