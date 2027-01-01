import Metal
import os

final class CanvasTexture {
    let canvas: BitmapCanvas
    private let textures: [MTLTexture]
    private let front = OSAllocatedUnfairLock(initialState: 0)

    init?(device: MTLDevice, width: Int, height: Int) {
        guard let canvas = BitmapCanvas(width: width, height: height),
              let first = canvas.makeTexture(device: device),
              let second = canvas.makeTexture(device: device) else { return nil }
        self.canvas = canvas
        textures = [first, second]
    }

    var texture: MTLTexture { textures[front.withLock { $0 }] }

    func redraw(_ content: (BitmapCanvas) -> Void) {
        canvas.clear()
        content(canvas)
        let back = 1 - front.withLock { $0 }
        canvas.upload(to: textures[back])
        front.withLock { $0 = back }
    }
}
