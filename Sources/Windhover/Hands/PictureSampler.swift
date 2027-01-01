import CoreML
import CoreVideo
import simd

struct PictureSampler {
    enum Outside {
        case black, nearestEdge
    }

    private static let bytesPerPixel = 4
    private static let channels = 3

    let side: Int
    let outside: Outside
    let input: MLMultiArray

    init(side: Int, outside: Outside) throws {
        self.side = side
        self.outside = outside
        input = try MLMultiArray(shape: [1, Self.channels, side, side] as [NSNumber], dataType: .float32)
    }

    func fill(from picture: CVPixelBuffer, region: HandRegion) -> Bool {
        guard CVPixelBufferGetPixelFormatType(picture) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(picture, .readOnly) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(picture) else { return false }
        let source = Source(bytes: base.assumingMemoryBound(to: UInt8.self), rowBytes: CVPixelBufferGetBytesPerRow(picture),
                            width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture),
                            fadesOut: outside == .black)
        let origin = SIMD2<Float>(region.picturePoint(SIMD2(0, 0)))
        let across = (SIMD2<Float>(region.picturePoint(SIMD2(1, 0))) - origin) / Float(side)
        let down = (SIMD2<Float>(region.picturePoint(SIMD2(0, 1))) - origin) / Float(side)
        input.withUnsafeMutableBytes { raw, strides in
            let values = raw.bindMemory(to: Float.self)
            for row in 0..<side {
                let start = origin + down * Float(row)
                for column in 0..<side {
                    let colour = source.colour(at: start + across * Float(column))
                    let place = row * strides[2] + column * strides[3]
                    values[place] = colour.z
                    values[place + strides[1]] = colour.y
                    values[place + 2 * strides[1]] = colour.x
                }
            }
        }
        return true
    }

    private struct Source {
        let bytes: UnsafePointer<UInt8>
        let rowBytes: Int
        let width: Int
        let height: Int
        let fadesOut: Bool

        func colour(at point: SIMD2<Float>) -> SIMD4<Float> {
            let corner = point.rounded(.down)
            let part = point - corner
            let x = Int(corner.x), y = Int(corner.y)
            let top = pixel(x, y) * (1 - part.x) + pixel(x + 1, y) * part.x
            let bottom = pixel(x, y + 1) * (1 - part.x) + pixel(x + 1, y + 1) * part.x
            return (top * (1 - part.y) + bottom * part.y) / 255
        }

        private func pixel(_ x: Int, _ y: Int) -> SIMD4<Float> {
            if fadesOut, x < 0 || y < 0 || x >= width || y >= height { return .zero }
            let place = min(max(y, 0), height - 1) * rowBytes + min(max(x, 0), width - 1) * PictureSampler.bytesPerPixel
            return SIMD4(Float(bytes[place]), Float(bytes[place + 1]), Float(bytes[place + 2]), 0)
        }
    }
}
