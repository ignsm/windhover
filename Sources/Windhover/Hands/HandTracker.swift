import CoreVideo
import os
import QuartzCore
import Vision

final class HandTracker {
    struct Look {
        var hands: [Hand]
        var heightShare: Double
        var person: CVPixelBuffer?
        var picture: SurfaceFrame
        var time: CFTimeInterval
    }

    private struct State {
        var isBusy = false
        var isOn = false
        var cutsOut = false
        var seen = 0
        var lastLook = 0.0
        var lastNear = 0.0
    }

    private static let looksPerSecond = 30.0
    private static let holdSeconds = 0.5

    var onLook: ((Look) -> Void)?
    private let queue = DispatchQueue(label: "windhover.hands", qos: .userInitiated)
    private let state = OSAllocatedUnfairLock(initialState: State())

    var isOn: Bool { state.withLock { $0.isOn } }

    func set(isOn: Bool, cutsOut: Bool) {
        state.withLock {
            $0.isOn = isOn
            $0.cutsOut = cutsOut
        }
    }

    var handsInView: Int? {
        state.withLock { CACurrentMediaTime() - $0.lastLook < 1 ? $0.seen : nil }
    }

    func afterPendingLooks(_ work: @escaping () -> Void) {
        queue.async(execute: work)
    }

    func process(_ picture: CVPixelBuffer, frame: SurfaceFrame) {
        let time = CACurrentMediaTime()
        guard let wantsOutline = state.withLock({ state -> Bool? in
            guard state.isOn, !state.isBusy, time - state.lastLook >= 0.9 / Self.looksPerSecond else { return nil }
            state.isBusy = true
            state.lastLook = time
            return state.cutsOut && time - state.lastNear < Self.holdSeconds
        }) else { return }
        queue.async { [self] in
            let pose = VNDetectHumanHandPoseRequest()
            pose.maximumHandCount = 2
            let handler = VNImageRequestHandler(cvPixelBuffer: picture)
            try? handler.perform([pose])
            let tall = Double(CVPixelBufferGetHeight(picture)) / Double(max(CVPixelBufferGetWidth(picture), 1))
            let hands = (pose.results ?? []).compactMap { Hand($0, heightShare: tall) }
            let near = hands.filter { $0.size >= HandGestures.smallestHand }.count
            var person: CVPixelBuffer?
            if near > 0 ? state.withLock({ $0.cutsOut }) : wantsOutline {
                let outline = VNGeneratePersonSegmentationRequest()
                outline.qualityLevel = .balanced
                outline.outputPixelFormat = kCVPixelFormatType_OneComponent8
                try? handler.perform([outline])
                person = outline.results?.first?.pixelBuffer
            }
            let stillOn = state.withLock { state -> Bool in
                state.isBusy = false
                state.seen = near
                if near > 0 { state.lastNear = time }
                return state.isOn
            }
            if stillOn { onLook?(Look(hands: hands, heightShare: tall, person: person, picture: frame, time: time)) }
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
