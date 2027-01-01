import CoreVideo
import os
import QuartzCore
import Vision

final class HandTracker {
    private struct State {
        var isBusy = false
        var isOn = false
        var seen = 0
        var lastLook = 0.0
    }

    private static let looksPerSecond = 30.0

    struct Look {
        var hands: [Hand]
        var heightShare: Double
        var skin: SIMD3<Float>?
        var time: CFTimeInterval
    }

    var onLook: ((Look) -> Void)?
    private let queue = DispatchQueue(label: "windhover.hands", qos: .userInitiated)
    private let state = OSAllocatedUnfairLock(initialState: State())

    var isOn: Bool {
        get { state.withLock { $0.isOn } }
        set { state.withLock { $0.isOn = newValue } }
    }

    var handsInView: Int? {
        state.withLock { CACurrentMediaTime() - $0.lastLook < 1 ? $0.seen : nil }
    }

    func afterPendingLooks(_ work: @escaping () -> Void) {
        queue.async(execute: work)
    }

    func process(_ picture: CVPixelBuffer) {
        let time = CACurrentMediaTime()
        guard state.withLock({ state -> Bool in
            guard state.isOn, !state.isBusy, time - state.lastLook >= 0.9 / Self.looksPerSecond else { return false }
            state.isBusy = true
            state.lastLook = time
            return true
        }) else { return }
        queue.async { [self] in
            let request = VNDetectHumanHandPoseRequest()
            request.maximumHandCount = 2
            try? VNImageRequestHandler(cvPixelBuffer: picture).perform([request])
            let tall = Double(CVPixelBufferGetHeight(picture)) / Double(max(CVPixelBufferGetWidth(picture), 1))
            let hands = (request.results ?? []).compactMap { Hand($0, heightShare: tall) }
            let stillOn = state.withLock { state -> Bool in
                state.isBusy = false
                state.seen = hands.filter { $0.size >= HandGestures.smallestHand }.count
                return state.isOn
            }
            guard stillOn else { return }
            let near = hands.filter { $0.size >= HandGestures.smallestHand }
            onLook?(Look(hands: hands, heightShare: tall, skin: SkinTone.sample(near, in: picture, heightShare: tall),
                         time: time))
        }
    }
}

extension Hand {
    private static let chains: [[VNHumanHandPoseObservation.JointName]] = [
        [.thumbCMC, .thumbMP, .thumbIP, .thumbTip],
        [.indexMCP, .indexPIP, .indexDIP, .indexTip],
        [.middleMCP, .middlePIP, .middleDIP, .middleTip],
        [.ringMCP, .ringPIP, .ringDIP, .ringTip],
        [.littleMCP, .littlePIP, .littleDIP, .littleTip],
    ]
    private static let needed: [VNHumanHandPoseObservation.JointName] = [.wrist, .thumbTip, .indexTip, .middleMCP]

    init?(_ observation: VNHumanHandPoseObservation, heightShare: Double) {
        guard let points = try? observation.recognizedPoints(.all) else { return nil }
        func place(_ joint: VNHumanHandPoseObservation.JointName, atLeast confidence: Float) -> SIMD2<Double>? {
            guard let point = points[joint], point.confidence > confidence else { return nil }
            return SIMD2(point.location.x, (1 - point.location.y) * heightShare)
        }
        guard Self.needed.allSatisfy({ place($0, atLeast: 0.3) != nil }), let wrist = place(.wrist, atLeast: 0.3) else {
            return nil
        }
        self.init(wrist: wrist, fingers: Self.chains.map { $0.compactMap { place($0, atLeast: 0.15) } })
    }
}
