import CoreVideo
import simd

struct PalmDetector {
    private static let inputSide = 192

    private let model: HandModel
    private let sampler: PictureSampler
    private let decoder: PalmDecoder

    init(folder: URL, smallestScore: Double) throws {
        model = try HandModel(name: "PalmDetector", folder: folder)
        sampler = try PictureSampler(side: Self.inputSide, outside: .black)
        decoder = PalmDecoder(anchors: PalmAnchors.centres(inputSide: Self.inputSide),
                              inputSide: Double(Self.inputSide), smallestScore: smallestScore)
    }

    func palms(in picture: CVPixelBuffer) -> [Palm] {
        let whole = HandRegion.whole(pictureSize: picture.pixelSize)
        guard sampler.fill(from: picture, region: whole),
              let outputs = model.outputs(["boxes", "scores"], for: sampler.input) else { return [] }
        return PalmSuppression.merged(decoder.palms(boxes: outputs[0], logits: outputs[1]))
            .map { $0.mapped(whole.picturePoint) }
    }
}

extension CVPixelBuffer {
    var pixelSize: SIMD2<Double> {
        SIMD2(Double(CVPixelBufferGetWidth(self)), Double(CVPixelBufferGetHeight(self)))
    }
}
