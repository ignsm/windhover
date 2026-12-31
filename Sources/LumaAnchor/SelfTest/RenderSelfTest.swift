import Foundation
import Metal
import simd

/// Off-screen proof that the picture reaches the display unchanged whenever
/// the geometry allows it: head-locked, pixel-snapped flat pan, 2:1 downscale.
enum RenderSelfTest {
    static func run() throws -> Bool {
        guard let device = MTLCreateSystemDefaultDevice(), let canvas = TestPattern.makeCanvas(),
              let pattern = canvas.makeTexture(device: device) else {
            throw RendererError.setupFailed("No Metal device or test pattern")
        }
        let renderer = try Renderer(device: device)
        let reference = bytes(of: pattern)
        var layout = SceneLayout()
        var passed = true

        let headLocked = SceneGeometry.headLocked(layout: layout)
        for mode in [SamplingMode.nearest, .bilinear, .sharpBilinear, .bicubic] {
            let output = try render(renderer, mapping: headLocked, source: pattern, mode: mode)
            passed = report("head-locked 1:1, \(mode.title)", mismatches(output, reference, shift: .zero)) && passed
        }

        // Head turned 3.1 degrees right and 1.3 up, picture panned and snapped to whole pixels.
        layout.projection = .flatPan
        layout.rollCompensation = false
        let anchor = Pose.identity
        let head = Pose(orientation: simd_quatd(yaw: radians(-3.137), pitch: radians(1.291)), position: .zero)
        let free = SceneGeometry.mapping(head: head, anchor: anchor, layout: layout)
        if let snapped = free.snapped(at: layout.displayCentre)?.mapping {
            let origin = snapped.texel(at: SIMD2(0.5, 0.5)) - SIMD2(0.5, 0.5)
            let shift = SIMD2(Int(origin.x.rounded()), Int(origin.y.rounded()))
            let output = try render(renderer, mapping: snapped, source: pattern, mode: .bicubic)
            passed = report("flat pan, pixel snap, shift \(shift.x),\(shift.y) px", mismatches(output, reference, shift: shift)) && passed
            let unsnapped = try render(renderer, mapping: free, source: pattern, mode: .bicubic)
            let blurred = mismatches(unsnapped, reference, shift: shift)
            print("INFO flat pan without snap differs in \(blurred) values, which is what snapping removes")
        } else {
            passed = report("flat pan snap is available", 1) && passed
        }

        // Native 2x capture shown at 100%: the area filter must give back the 1x picture.
        if let doubled = doubledTexture(from: reference, device: device) {
            var retina = SceneLayout()
            retina.textureSize = SIMD2(Double(doubled.width), Double(doubled.height))
            let mapping = SceneGeometry.headLocked(layout: retina)
            let output = try render(renderer, mapping: mapping, source: doubled, mode: .bicubic)
            passed = report("2:1 downscale through the area filter", mismatches(output, reference, shift: .zero)) && passed
        }
        return passed
    }

    private static let width = TestPattern.size.width, height = TestPattern.size.height

    private static func report(_ name: String, _ differences: Int) -> Bool {
        print("\(differences == 0 ? "PASS" : "FAIL") \(name): \(differences) differing values")
        return differences == 0
    }

    private static func render(_ renderer: Renderer, mapping: ScreenMapping, source: MTLTexture,
                               mode: SamplingMode) throws -> [UInt8] {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.pixelFormat, width: width,
                                                                  height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let target = renderer.device.makeTexture(descriptor: descriptor),
              let commandBuffer = renderer.commandQueue.makeCommandBuffer() else {
            throw RendererError.setupFailed("No off-screen target")
        }
        var frame = Renderer.Frame()
        frame.mapping = mapping
        frame.source = source
        frame.sampling = mode
        renderer.encode(frame, into: target, commandBuffer: commandBuffer)
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        return bytes(of: target)
    }

    private static func bytes(of texture: MTLTexture) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: texture.width * texture.height * 4)
        texture.getBytes(&data, bytesPerRow: texture.width * 4,
                         from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        return data
    }

    /// Counts colour values that differ where `output` pixel (x, y) should show `reference` pixel (x, y) + shift.
    private static func mismatches(_ output: [UInt8], _ reference: [UInt8], shift: SIMD2<Int>) -> Int {
        var count = 0
        for y in 0..<height {
            let sourceY = y + shift.y
            for x in 0..<width {
                let sourceX = x + shift.x
                let inside = sourceX >= 0 && sourceX < width && sourceY >= 0 && sourceY < height
                for channel in 0..<3 {
                    let expected = inside ? reference[(sourceY * width + sourceX) * 4 + channel] : 0
                    if output[(y * width + x) * 4 + channel] != expected { count += 1 }
                }
            }
        }
        return count
    }

    private static func doubledTexture(from reference: [UInt8], device: MTLDevice) -> MTLTexture? {
        var doubled = [UInt8](repeating: 0, count: width * height * 16)
        for y in 0..<(height * 2) {
            for x in 0..<(width * 2) {
                let from = ((y / 2) * width + x / 2) * 4, to = (y * width * 2 + x) * 4
                for channel in 0..<4 { doubled[to + channel] = reference[from + channel] }
            }
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.pixelFormat, width: width * 2,
                                                                  height: height * 2, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width * 2, height * 2), mipmapLevel: 0, withBytes: doubled,
                        bytesPerRow: width * 8)
        return texture
    }
}
