import CoreVideo
import os
import QuartzCore
import Vision

final class HandTracker {
    struct Look {
        var hands: [Hand]
        var blobs: [SIMD2<Double>]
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
        var lastPicture = 0.0
    }

    private static let looksPerSecond = 30.0
    private static let holdSeconds = 0.5
    private static let stallSeconds = 2.0

    var onLook: ((Look) -> Void)?
    let dump = CameraDump()
    private var landmarker: HandLandmarker?
    private var triedLandmarker = false

    func modelsChanged() {
        queue.async { [self] in
            landmarker = nil
            triedLandmarker = false
        }
    }
    private let queue = DispatchQueue(label: "windhover.hands", qos: .userInitiated)
    private let state = OSAllocatedUnfairLock(initialState: State())

    var isOn: Bool { state.withLock { $0.isOn } }

    func set(isOn: Bool, cutsOut: Bool) {
        state.withLock {
            if isOn, !$0.isOn { $0.lastPicture = CACurrentMediaTime() }
            $0.isOn = isOn
            $0.cutsOut = cutsOut
        }
    }

    var handsInView: Int? {
        state.withLock { CACurrentMediaTime() - $0.lastLook < 1 ? $0.seen : nil }
    }

    enum Stall: String {
        case camera, recognition
    }

    var stall: Stall? {
        let time = CACurrentMediaTime()
        return state.withLock {
            guard $0.isOn else { return nil }
            if time - $0.lastPicture > Self.stallSeconds { return .camera }
            return $0.isBusy && time - $0.lastLook > Self.stallSeconds ? .recognition : nil
        }
    }

    func recover() {
        let time = CACurrentMediaTime()
        state.withLock {
            $0.isBusy = false
            $0.lastPicture = time
            $0.lastLook = time
        }
    }

    func afterPendingLooks(_ work: @escaping () -> Void) {
        queue.async(execute: work)
    }

    func process(_ picture: CVPixelBuffer, frame: SurfaceFrame) {
        if isOn { dump.add(picture) } else { dump.close() }
        let time = CACurrentMediaTime()
        guard let wantsOutline = state.withLock({ state -> Bool? in
            state.lastPicture = time
            guard state.isOn, !state.isBusy, time - state.lastLook >= 0.9 / Self.looksPerSecond else { return nil }
            state.isBusy = true
            state.lastLook = time
            return state.cutsOut && time - state.lastNear < Self.holdSeconds
        }) else { return }
        queue.async { [self] in
            let handler = VNImageRequestHandler(cvPixelBuffer: picture)
            let tall = Double(CVPixelBufferGetHeight(picture)) / Double(max(CVPixelBufferGetWidth(picture), 1))
            if !triedLandmarker {
                triedLandmarker = true
                landmarker = HandModelStore.isInstalled ? try? HandLandmarker() : nil
            }
            var hands: [Hand] = []
            var blobs: [SIMD2<Double>] = []
            if let landmarker {
                hands = landmarker.hands(in: picture, time: time).map { Hand($0, heightShare: tall) }
                blobs = hands.map(\.middle)
            } else {
                let pose = VNDetectHumanHandPoseRequest()
                pose.maximumHandCount = 2
                try? handler.perform([pose])
                hands = (pose.results ?? []).compactMap { Hand($0, heightShare: tall) }
                blobs = (pose.results ?? []).compactMap { Hand.blob($0, heightShare: tall) }
            }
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
            if stillOn { onLook?(Look(hands: hands, blobs: blobs, heightShare: tall, person: person, picture: frame, time: time)) }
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

    static func blob(_ observation: VNHumanHandPoseObservation, heightShare: Double) -> SIMD2<Double>? {
        let seen = ((try? observation.recognizedPoints(.all)) ?? [:]).values.filter { $0.confidence > 0.1 }
        guard seen.count >= 4 else { return nil }
        let sum = seen.reduce(SIMD2<Double>(0, 0)) { $0 + SIMD2($1.location.x, (1 - $1.location.y) * heightShare) }
        return sum / Double(seen.count)
    }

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
