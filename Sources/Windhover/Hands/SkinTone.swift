import CoreVideo
import simd

enum SkinTone {
    static let usual = SIMD2<Float>(0.43, 0.31)

    static func chroma(of colour: SIMD3<Float>) -> SIMD2<Float> {
        let sum = max(colour.x + colour.y + colour.z, 0.05)
        return SIMD2(colour.x / sum, colour.y / sum)
    }

    static func sample(_ hands: [Hand], in picture: CVPixelBuffer, heightShare: Double) -> SIMD3<Float>? {
        guard !hands.isEmpty, CVPixelBufferGetPixelFormatType(picture) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(picture, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(picture)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let width = CVPixelBufferGetWidth(picture), height = CVPixelBufferGetHeight(picture)
        let rowBytes = CVPixelBufferGetBytesPerRow(picture)
        var sum = SIMD3<Float>(repeating: 0)
        var count: Float = 0
        for hand in hands {
            let knuckles = [1, 2, 4].compactMap { hand.fingers[$0].first }
            for knuckle in knuckles {
                let place = (hand.wrist + knuckle) / 2
                let x = Int(place.x * Double(width)), y = Int(place.y / max(heightShare, 1e-6) * Double(height))
                for row in max(y - 2, 0)...min(max(y + 2, 0), height - 1) {
                    for column in max(x - 2, 0)...min(max(x + 2, 0), width - 1) {
                        let pixel = base + row * rowBytes + column * 4
                        sum += SIMD3(Float(pixel[2]), Float(pixel[1]), Float(pixel[0])) / 255
                        count += 1
                    }
                }
            }
        }
        return count > 0 ? sum / count : nil
    }
}
