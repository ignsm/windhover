import AppKit
import Metal

final class BitmapCanvas {
    let width: Int
    let height: Int
    let context: CGContext

    init?(width: Int, height: Int) {
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: info) else { return nil }
        self.width = width
        self.height = height
        self.context = context
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.setShouldSmoothFonts(false)
    }

    func draw(_ body: () -> Void) {
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        body()
        NSGraphicsContext.current = previous
    }

    func clear() {
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
    }

    func fill(_ rect: CGRect, _ color: NSColor) {
        context.setFillColor(color.cgColor)
        context.fill(rect)
    }

    func text(_ string: String, at point: CGPoint, font: NSFont, color: NSColor = .white) {
        draw {
            NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color]).draw(at: point)
        }
    }

    func makeTexture(device: MTLDevice) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.pixelFormat, width: width,
                                                                  height: height, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        upload(to: texture)
        return texture
    }

    func upload(to texture: MTLTexture) {
        guard let data = context.data, texture.width == width, texture.height == height else { return }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data,
                        bytesPerRow: context.bytesPerRow)
    }
}
