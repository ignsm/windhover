import CoreMedia
import Metal

struct SurfaceFrame {
    let texture: MTLTexture
    private let surfaceOwner: CMSampleBuffer

    init?(_ sampleBuffer: CMSampleBuffer, device: MTLDevice) {
        guard let pixelBuffer = sampleBuffer.imageBuffer,
              let surface = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue() else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.pixelFormat, width: CVPixelBufferGetWidth(pixelBuffer),
            height: CVPixelBufferGetHeight(pixelBuffer), mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor, iosurface: surface, plane: 0) else { return nil }
        self.texture = texture
        surfaceOwner = sampleBuffer
    }
}
