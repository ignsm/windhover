import CoreVideo
import os
import QuartzCore
import Vision

final class HandTracker {
    var onHands: (([Hand], Double, CFTimeInterval) -> Void)?
    private let queue = DispatchQueue(label: "windhover.hands", qos: .userInitiated)
    private let state = OSAllocatedUnfairLock(initialState: (isBusy: false, isOn: false, seen: 0, at: 0.0))

    var isOn: Bool {
        get { state.withLock { $0.isOn } }
        set { state.withLock { $0.isOn = newValue } }
    }

    var handsInView: Int? {
        state.withLock { CACurrentMediaTime() - $0.at < 1 ? $0.seen : nil }
    }

    func process(_ picture: CVPixelBuffer) {
        guard state.withLock({ state -> Bool in
            guard state.isOn, !state.isBusy else { return false }
            state.isBusy = true
            return true
        }) else { return }
        queue.async { [self] in
            let time = CACurrentMediaTime()
            let request = VNDetectHumanHandPoseRequest()
            request.maximumHandCount = 2
            try? VNImageRequestHandler(cvPixelBuffer: picture).perform([request])
            let tall = Double(CVPixelBufferGetHeight(picture)) / Double(max(CVPixelBufferGetWidth(picture), 1))
            let hands = (request.results ?? []).compactMap { Hand($0, heightShare: tall) }
            state.withLock {
                $0.isBusy = false
                $0.seen = hands.filter { $0.size >= HandGestures.smallestHand }.count
                $0.at = time
            }
            onHands?(hands, tall, time)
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

    init?(_ observation: VNHumanHandPoseObservation, heightShare: Double) {
        guard let points = try? observation.recognizedPoints(.all) else { return nil }
        func place(_ joint: VNHumanHandPoseObservation.JointName) -> SIMD2<Double>? {
            guard let point = points[joint], point.confidence > 0.3 else { return nil }
            return SIMD2(point.location.x, (1 - point.location.y) * heightShare)
        }
        guard let wrist = place(.wrist) else { return nil }
        let fingers = Self.chains.map { $0.compactMap(place) }
        guard fingers.allSatisfy({ $0.count == 4 }) else { return nil }
        self.init(wrist: wrist, fingers: fingers)
    }
}
