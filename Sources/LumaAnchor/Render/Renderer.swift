import Foundation
import Metal
import simd

/// Draws the virtual monitor into a render target with one full-screen pass.
final class Renderer {
    struct Frame {
        var mapping = ScreenMapping()
        var source: MTLTexture?
        var sampling = SamplingMode.bicubic
        var hud: MTLTexture?
        var hudOrigin = SIMD2<Float>(24, 24)
        /// 0 leaves the picture untouched, 1 is the strongest sharpening.
        var sharpness: Float = 0
        /// Camera picture drawn around the monitor, head-locked, and how strongly.
        var backdrop: MTLTexture?
        var backdropOpacity: Float = 0
    }

    private struct Uniforms {
        var mapping = matrix_identity_float3x3
        var textureSize = SIMD2<Float>(1, 1)
        var samplingMode: Int32 = 1
        var visible: Int32 = 0
        var hudRect = SIMD4<Float>(repeating: 0)
        var sharpness: Float = 0
        var backdropOpacity: Float = 0
        var monitorOpacity: Float = 1
        var backdropMap = SIMD4<Float>(1, 1, 1, 1)
    }

    static let pixelFormat = MTLPixelFormat.bgra8Unorm

    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let linearSampler: MTLSamplerState
    private let mipSampler: MTLSamplerState
    private let placeholder: MTLTexture
    private var mipTexture: MTLTexture?
    private weak var mipSource: MTLTexture?

    init(device: MTLDevice) throws {
        self.device = device
        // The shader ships as source and is compiled here, so building the app
        // does not need Xcode's separate Metal toolchain.
        guard let queue = device.makeCommandQueue(),
              let url = Bundle.main.url(forResource: "Shaders", withExtension: "metal") else {
            throw RendererError.setupFailed("Metal queue or shader source is unavailable")
        }
        commandQueue = queue
        let library = try device.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "fullscreenVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "monitorFragment")
        descriptor.colorAttachments[0].pixelFormat = Self.pixelFormat
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)

        let linear = MTLSamplerDescriptor()
        linear.minFilter = .linear
        linear.magFilter = .linear
        linear.sAddressMode = .clampToEdge
        linear.tAddressMode = .clampToEdge
        let mip = MTLSamplerDescriptor()
        mip.minFilter = .linear
        mip.magFilter = .linear
        mip.mipFilter = .linear
        mip.maxAnisotropy = 8
        mip.sAddressMode = .clampToEdge
        mip.tAddressMode = .clampToEdge
        let blank = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.pixelFormat, width: 1, height: 1,
                                                             mipmapped: false)
        guard let linearState = device.makeSamplerState(descriptor: linear),
              let mipState = device.makeSamplerState(descriptor: mip),
              let blankTexture = device.makeTexture(descriptor: blank) else {
            throw RendererError.setupFailed("Metal samplers are unavailable")
        }
        linearSampler = linearState
        mipSampler = mipState
        placeholder = blankTexture
    }

    /// Encodes one frame into `target`. The caller presents and commits.
    func encode(_ frame: Frame, into target: MTLTexture, commandBuffer: MTLCommandBuffer) {
        var source = frame.source
        if frame.sampling == .mipmapped, let original = frame.source {
            source = mipmapped(copyOf: original, commandBuffer: commandBuffer)
        }

        var uniforms = Uniforms()
        uniforms.mapping = simd_float3x3(frame.mapping.matrix)
        uniforms.samplingMode = Int32(frame.sampling.rawValue)
        uniforms.sharpness = frame.sharpness
        if let source {
            uniforms.textureSize = SIMD2(Float(source.width), Float(source.height))
            uniforms.visible = frame.mapping.isVisible ? 1 : 0
        }
        if let backdrop = frame.backdrop, frame.backdropOpacity > 0 {
            // Fill the display with the camera picture, cropping whichever side is too long.
            let display = Float(target.width) / Float(target.height)
            let camera = Float(backdrop.width) / Float(backdrop.height)
            let share = camera > display ? SIMD2(display / camera, 1) : SIMD2(1, camera / display)
            uniforms.backdropOpacity = frame.backdropOpacity
            // With the room in view the part of the monitor still on the display turns half transparent.
            uniforms.monitorOpacity = 1 - 0.5 * frame.backdropOpacity
            uniforms.backdropMap = SIMD4(share.x, share.y, Float(target.width), Float(target.height))
        }
        if let hud = frame.hud {
            uniforms.hudRect = SIMD4(frame.hudOrigin.x, frame.hudOrigin.y, Float(hud.width), Float(hud.height))
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentTexture(source ?? placeholder, index: 0)
        encoder.setFragmentTexture(frame.hud ?? placeholder, index: 1)
        encoder.setFragmentTexture(frame.backdrop ?? placeholder, index: 2)
        encoder.setFragmentSamplerState(linearSampler, index: 0)
        encoder.setFragmentSamplerState(mipSampler, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    /// Capture surfaces have no mip chain, so mip sampling works on a private copy.
    private func mipmapped(copyOf source: MTLTexture, commandBuffer: MTLCommandBuffer) -> MTLTexture? {
        if mipTexture?.width != source.width || mipTexture?.height != source.height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: source.pixelFormat, width: source.width, height: source.height, mipmapped: true)
            descriptor.usage = [.shaderRead, .renderTarget]
            descriptor.storageMode = .private
            mipTexture = device.makeTexture(descriptor: descriptor)
            mipSource = nil
        }
        guard let mipTexture else { return source }
        if mipSource !== source, let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.copy(from: source, sourceSlice: 0, sourceLevel: 0, to: mipTexture, destinationSlice: 0,
                      destinationLevel: 0, sliceCount: 1, levelCount: 1)
            blit.generateMipmaps(for: mipTexture)
            blit.endEncoding()
            mipSource = source
        }
        return mipTexture
    }
}

enum RendererError: LocalizedError {
    case setupFailed(String)

    var errorDescription: String? {
        switch self {
        case .setupFailed(let reason): reason
        }
    }
}

extension simd_float3x3 {
    init(_ m: simd_double3x3) {
        self.init(columns: (SIMD3<Float>(m.columns.0), SIMD3<Float>(m.columns.1), SIMD3<Float>(m.columns.2)))
    }
}
