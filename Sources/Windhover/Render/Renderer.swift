import Foundation
import Metal
import simd

final class Renderer {
    struct Screen {
        var mapping = ScreenMapping()
        var source: MTLTexture?
    }

    struct Frame {
        var screens = [Screen()]
        var sampling = SamplingMode.bicubic
        var hud: MTLTexture?
        var hudOrigin = SIMD2<Float>(24, 24)
        var sharpness: Float = 0
        var backdrop: MTLTexture?
        var backdropOpacity: Float = 0
        var handMask: MTLTexture?
        var handSkin = SkinTone.usual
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
        var opaque: Int32 = 1
        var backdropMap = SIMD4<Float>(1, 1, 1, 1)
        var hands = SIMD4<Float>(repeating: 0)
    }

    static let pixelFormat = MTLPixelFormat.bgra8Unorm
    private static let handsOpacity: Float = 0.96

    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let linearSampler: MTLSamplerState
    private let mipSampler: MTLSamplerState
    private let placeholder: MTLTexture
    private struct Mip {
        let texture: MTLTexture
        weak var source: MTLTexture?
    }

    private var mips: [Int: Mip] = [:]

    init(device: MTLDevice) throws {
        self.device = device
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
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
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

    func encode(_ frame: Frame, into target: MTLTexture, commandBuffer: MTLCommandBuffer) {
        let screens = frame.screens.isEmpty ? [Screen()] : frame.screens
        var sources = screens.map(\.source)
        if frame.sampling == .mipmapped {
            sources = sources.enumerated().map { index, source in
                source.flatMap { mipmapped(copyOf: $0, slot: index, commandBuffer: commandBuffer) }
            }
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(frame.hud ?? placeholder, index: 1)
        encoder.setFragmentTexture(frame.backdrop ?? placeholder, index: 2)
        encoder.setFragmentTexture(frame.handMask ?? placeholder, index: 3)
        encoder.setFragmentSamplerState(linearSampler, index: 0)
        encoder.setFragmentSamplerState(mipSampler, index: 1)
        for (index, screen) in screens.enumerated() {
            var uniforms = uniforms(for: screen, source: sources[index], frame: frame, target: target)
            uniforms.opaque = index == 0 ? 1 : 0
            if index > 0 { uniforms.backdropOpacity = 0 }
            if index < screens.count - 1 { uniforms.hudRect = .zero }
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
            encoder.setFragmentTexture(sources[index] ?? placeholder, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        encoder.endEncoding()
    }

    private func uniforms(for screen: Screen, source: MTLTexture?, frame: Frame, target: MTLTexture) -> Uniforms {
        var uniforms = Uniforms()
        uniforms.mapping = simd_float3x3(screen.mapping.matrix)
        uniforms.samplingMode = Int32(frame.sampling.rawValue)
        uniforms.sharpness = frame.sharpness
        if let source {
            uniforms.textureSize = SIMD2(Float(source.width), Float(source.height))
            uniforms.visible = screen.mapping.isVisible ? 1 : 0
        }
        if let backdrop = frame.backdrop, frame.backdropOpacity > 0 || frame.handMask != nil {
            let display = Float(target.width) / Float(target.height)
            let camera = Float(backdrop.width) / Float(backdrop.height)
            let share = camera > display ? SIMD2(display / camera, 1) : SIMD2(1, camera / display)
            uniforms.backdropOpacity = frame.backdropOpacity
            uniforms.monitorOpacity = 1 - 0.5 * frame.backdropOpacity
            uniforms.backdropMap = SIMD4(share.x, share.y, Float(target.width), Float(target.height))
            if frame.handMask != nil {
                uniforms.hands = SIMD4(frame.handSkin.x, frame.handSkin.y, 0, Self.handsOpacity)
            }
        }
        if let hud = frame.hud {
            uniforms.hudRect = SIMD4(frame.hudOrigin.x, frame.hudOrigin.y, Float(hud.width), Float(hud.height))
        }
        return uniforms
    }

    private func mipmapped(copyOf source: MTLTexture, slot: Int, commandBuffer: MTLCommandBuffer) -> MTLTexture? {
        if mips[slot]?.texture.width != source.width || mips[slot]?.texture.height != source.height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: source.pixelFormat, width: source.width, height: source.height, mipmapped: true)
            descriptor.usage = [.shaderRead, .renderTarget]
            descriptor.storageMode = .private
            mips[slot] = device.makeTexture(descriptor: descriptor).map { Mip(texture: $0) }
        }
        guard let mip = mips[slot] else { return source }
        if mip.source !== source, let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.copy(from: source, sourceSlice: 0, sourceLevel: 0, to: mip.texture, destinationSlice: 0,
                      destinationLevel: 0, sliceCount: 1, levelCount: 1)
            blit.generateMipmaps(for: mip.texture)
            blit.endEncoding()
            mips[slot] = Mip(texture: mip.texture, source: source)
        }
        return mip.texture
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
