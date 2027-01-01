import Foundation
import simd

struct PalmDecoder {
    static let valuesPerBox = 4 + Palm.keypointCount * 2
    private static let largestLogit = 100.0

    let anchors: [SIMD2<Double>]
    let inputSide: Double
    let smallestScore: Double

    func palms(boxes: [Float], logits: [Float]) -> [Palm] {
        guard logits.count == anchors.count, boxes.count == anchors.count * Self.valuesPerBox else { return [] }
        return anchors.indices.compactMap { index in
            let score = Self.score(logit: Double(logits[index]))
            guard score >= smallestScore else { return nil }
            return palm(boxes[(index * Self.valuesPerBox)...].prefix(Self.valuesPerBox), anchor: anchors[index], score: score)
        }
    }

    private func palm(_ values: ArraySlice<Float>, anchor: SIMD2<Double>, score: Double) -> Palm? {
        func pair(_ offset: Int) -> SIMD2<Double> {
            let start = values.startIndex + offset * 2
            return SIMD2(Double(values[start]), Double(values[start + 1])) / inputSide
        }
        let centre = anchor + pair(0)
        let size = pair(1)
        guard size.x >= 0, size.y >= 0 else { return nil }
        return Palm(low: centre - size / 2, high: centre + size / 2,
                    keypoints: (0..<Palm.keypointCount).map { anchor + pair($0 + 2) }, score: score)
    }

    private static func score(logit: Double) -> Double {
        1 / (1 + exp(-min(max(logit, -largestLogit), largestLogit)))
    }
}
