import CoreVideo
import simd

struct LandmarkModel {
    private static let inputSide = 224
    private static let valuesPerPoint = 3

    private let model: HandModel
    private let sampler: PictureSampler

    init(folder: URL) throws {
        model = try HandModel(name: "HandLandmarks", folder: folder)
        sampler = try PictureSampler(side: Self.inputSide, outside: .nearestEdge)
    }

    func landmarks(in picture: CVPixelBuffer, region: HandRegion) -> Landmarks? {
        guard sampler.fill(from: picture, region: region),
              let outputs = model.outputs(["landmarks", "presence", "handedness"], for: sampler.input),
              outputs[0].count == Landmarks.count * Self.valuesPerPoint,
              let presence = outputs[1].first, let handedness = outputs[2].first else { return nil }
        let points = (0..<Landmarks.count).map { index -> SIMD2<Double> in
            let start = index * Self.valuesPerPoint
            let place = SIMD2(Double(outputs[0][start]), Double(outputs[0][start + 1]))
            return region.picturePoint(place / Double(Self.inputSide)) / picture.pixelSize
        }
        let depthScale = region.side / Double(Self.inputSide) / picture.pixelSize.x
        let depths = (0..<Landmarks.count).map { Double(outputs[0][$0 * Self.valuesPerPoint + 2]) * depthScale }
        return Landmarks(points: points, depths: depths, score: Double(presence), rightHandScore: Double(handedness))
    }
}
