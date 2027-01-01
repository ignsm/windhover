import Foundation
import simd

struct HandGestures {
    enum Event: Equatable {
        case tap(SIMD2<Double>)
        case scrollBegan(SIMD2<Double>), scroll(from: SIMD2<Double>, to: SIMD2<Double>), scrollEnded
        case dragBegan(SIMD2<Double>), drag(SIMD2<Double>), dragEnded
        case zoomBegan(SIMD2<Double>), zoom(Double), zoomEnded
        case swipe(Int)
    }

    enum Stage { case aiming, pressed, dragging }

    static let smallestHand = 0.07
    static let moveTravel = 0.025
    static let holdSeconds = 0.8
    private static let tightPinch = 0.25
    private static let loosePinch = 0.45
    private static let framesToBegin = 2
    private static let framesToRelease = 3
    private static let lostSeconds = 0.25
    private static let sameHand = 0.2
    private static let stillTravel = 0.0015
    private static let releaseTravel = 0.08
    private static let aimSeconds = 0.6
    private static let aimGap = 0.6

    private enum Mode: Equatable {
        case idle
        case press(since: Double, from: SIMD2<Double>, at: SIMD2<Double>)
        case scroll(at: SIMD2<Double>)
        case drag(at: SIMD2<Double>)
        case zoom(startGap: Double)
    }

    private enum Seen { case held(SIMD2<Double>), released, missing, gone }

    private var mode = Mode.idle
    private var candidate: (two: Bool, count: Int)?
    private var lastSeen = 0.0
    private var openFrames = 0
    private var wave = WaveDetector()
    private var waitsForRelease = false
    private var aims: [(time: Double, point: SIMD2<Double>, gap: Double)] = []
    private var aimOffset = SIMD2<Double>(0, 0)

    var markOffset: SIMD2<Double> { stage == .aiming ? SIMD2(0, 0) : aimOffset }

    var stage: Stage {
        switch mode {
        case .idle, .zoom: .aiming
        case .press, .scroll: .pressed
        case .drag: .dragging
        }
    }

    mutating func update(hands: [Hand], blobs: [SIMD2<Double>]? = nil, time: Double,
                         headIsTurning: Bool = false) -> [Event] {
        let near = hands.filter { $0.size >= Self.smallestHand }
        let tight = near.filter { $0.pinchGap < Self.tightPinch }
        aims.removeAll { time - $0.time > Self.aimSeconds || near.count != 1 }
        if near.count == 1 { aims.append((time, near[0].pinchPoint, near[0].pinchGap)) }
        switch mode {
        case .idle:
            if waitsForRelease {
                waitsForRelease = near.contains { $0.pinchGap < Self.loosePinch }
                return []
            }
            return begin(tight, near: near, blobs: blobs, time: time, headIsTurning: headIsTurning)
        case .press(let since, let from, let place):
            if let centre = secondHandJoined(tight, time) { return [.zoomBegan(centre)] }
            switch look(for: place, near: near, time: time) {
            case .missing: return []
            case .gone: return end([], time)
            case .released: return end([.tap(from + aimOffset)], time)
            case .held(let point):
                if simd_distance(point, from) >= Self.moveTravel {
                    mode = .scroll(at: point)
                    return [.scrollBegan(from + aimOffset), .scroll(from: from, to: point)]
                }
                guard time - since >= Self.holdSeconds else {
                    mode = .press(since: since, from: from, at: point)
                    return []
                }
                mode = .drag(at: point)
                return [.dragBegan(point + aimOffset)]
            }
        case .scroll(let place):
            if let centre = secondHandJoined(tight, time) { return [.scrollEnded, .zoomBegan(centre)] }
            switch look(for: place, near: near, time: time) {
            case .missing: return []
            case .gone, .released: return end([.scrollEnded], time)
            case .held(let point):
                guard simd_distance(point, place) >= Self.stillTravel else { return [] }
                mode = .scroll(at: point)
                return [.scroll(from: place, to: point)]
            }
        case .drag(let place):
            if let centre = secondHandJoined(tight, time) { return [.dragEnded, .zoomBegan(centre)] }
            switch look(for: place, near: near, time: time) {
            case .missing: return []
            case .gone, .released: return end([.dragEnded], time)
            case .held(let point):
                guard simd_distance(point, place) >= Self.stillTravel else { return [] }
                mode = .drag(at: point)
                return [.drag(point + aimOffset)]
            }
        case .zoom(let startGap):
            return zoom(startGap, near.filter { $0.pinchGap < Self.loosePinch }, time)
        }
    }

    private mutating func begin(_ tight: [Hand], near: [Hand], blobs: [SIMD2<Double>]?, time: Double,
                                headIsTurning: Bool) -> [Event] {
        guard !tight.isEmpty else {
            candidate = nil
            guard !headIsTurning else {
                wave.forget()
                return []
            }
            return wave.update(near: near, blobs: blobs, time: time).map { [.swipe($0)] } ?? []
        }
        wave.forget()
        let two = tight.count >= 2
        let count = candidate.map { $0.two == two ? $0.count + 1 : 1 } ?? 1
        candidate = (two, count)
        guard count >= Self.framesToBegin else { return [] }
        candidate = nil
        lastSeen = time
        guard two else {
            let open = aims.lastIndex { $0.gap > Self.aimGap }
            aimOffset = open.map { aims[max($0 - 2, 0)].point - tight[0].pinchPoint } ?? SIMD2(0, 0)
            mode = .press(since: time, from: tight[0].pinchPoint, at: tight[0].pinchPoint)
            return []
        }
        let span = Self.span(tight)
        guard span.gap > 0.05 else { return [] }
        mode = .zoom(startGap: span.gap)
        return [.zoomBegan(span.centre)]
    }

    private mutating func look(for place: SIMD2<Double>, near: [Hand], time: Double) -> Seen {
        let close = near.filter { simd_distance($0.pinchPoint, place) < Self.sameHand }
        guard let hand = close.min(by: {
            simd_distance($0.pinchPoint, place) < simd_distance($1.pinchPoint, place)
        }) else { return time - lastSeen > Self.lostSeconds ? .gone : .missing }
        lastSeen = time
        openFrames = hand.pinchGap < Self.loosePinch ? 0 : openFrames + 1
        if openFrames == 0 { return .held(hand.pinchPoint) }
        guard openFrames >= Self.framesToRelease else { return .held(place) }
        return simd_distance(hand.pinchPoint, place) < Self.releaseTravel ? .released : .gone
    }

    private mutating func end(_ events: [Event], _ time: Double) -> [Event] {
        mode = .idle
        candidate = nil
        openFrames = 0
        wave.rest(until: time + 0.4)
        return events
    }

    private mutating func secondHandJoined(_ tight: [Hand], _ time: Double) -> SIMD2<Double>? {
        guard tight.count >= 2 else {
            candidate = nil
            return nil
        }
        let count = (candidate?.two == true ? candidate?.count ?? 0 : 0) + 1
        candidate = (true, count)
        let span = Self.span(tight)
        guard count >= Self.framesToBegin, span.gap > 0.05 else { return nil }
        candidate = nil
        mode = .zoom(startGap: span.gap)
        lastSeen = time
        return span.centre
    }

    private mutating func zoom(_ startGap: Double, _ held: [Hand], _ time: Double) -> [Event] {
        guard held.count >= 2 else {
            guard time - lastSeen > Self.lostSeconds else { return [] }
            waitsForRelease = true
            return end([.zoomEnded], time)
        }
        lastSeen = time
        let span = Self.span(held)
        return [.zoom(span.gap / startGap)]
    }

    private static func span(_ hands: [Hand]) -> (gap: Double, centre: SIMD2<Double>) {
        let first = hands[0].pinchPoint, second = hands[1].pinchPoint
        return (simd_distance(first, second), (first + second) / 2)
    }
}
