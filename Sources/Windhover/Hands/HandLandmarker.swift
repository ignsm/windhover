import CoreVideo
import Foundation
import simd

final class HandLandmarker {
    private static let mostHands = 2
    private static let smallestPalmScore = 0.4
    private static let smallestHandScore = 0.4
    private static let sameHandOverlap = 0.4
    private static let longestGap = 0.5

    private let detector: PalmDetector
    private let model: LandmarkModel
    private var regions: [HandRegion] = []
    private var lastTime = -Double.infinity

    init(folder: URL? = Bundle.main.resourceURL) throws {
        guard let folder else { throw HandModel.Failure.missing("Resources") }
        detector = try PalmDetector(folder: folder, smallestScore: Self.smallestPalmScore)
        model = try LandmarkModel(folder: folder)
    }

    func hands(in pixelBuffer: CVPixelBuffer, time: Double) -> [Landmarks] {
        if !(0...Self.longestGap).contains(time - lastTime) { regions = [] }
        lastTime = time
        if regions.count < Self.mostHands { addNewHands(from: pixelBuffer) }
        let found = regions.compactMap { model.landmarks(in: pixelBuffer, region: $0) }
            .filter { $0.score >= Self.smallestHandScore }
        let size = pixelBuffer.pixelSize
        let hands = HandDuplicates.removed(from: found, pictureSize: size)
        regions = hands.map { hand in HandRegion(handPoints: hand.points.map { $0 * size }) }
        return hands
    }

    private func addNewHands(from picture: CVPixelBuffer) {
        for palm in detector.palms(in: picture).prefix(Self.mostHands) {
            let region = HandRegion(palm: palm)
            guard regions.count < Self.mostHands else { return }
            if !regions.contains(where: { $0.overlap(with: region) > Self.sameHandOverlap }) { regions.append(region) }
        }
    }
}
