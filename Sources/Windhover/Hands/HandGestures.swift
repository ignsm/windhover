import Foundation
import simd

struct HandGestures {
    enum Event: Equatable {
        case levelBegan(GlassesLevel), levelStep(GlassesLevel, Int), levelEnded
        case resizeBegan, resize(Double, turn: Double), resizeEnded
        case scrollBegan, scroll(SIMD2<Double>), pageZoom(Int), scrollEnded
        case swipe(Int)
    }

    static let smallestHand = 0.07
    static let edgeShare = 0.38
    static let stepTravel = 0.045
    static let axisTravel = 0.03
    static let zoomTravel = 0.07
    private static let tightPinch = 0.25
    private static let loosePinch = 0.45
    private static let framesToBegin = 3

    private enum Mode: Equatable {
        case idle
        case level(GlassesLevel, anchor: Double, at: SIMD2<Double>)
        case resize(startGap: Double, startAngle: Double)
        case scroll(at: SIMD2<Double>, anchor: SIMD2<Double>, axis: Axis)
    }

    private enum Axis { case undecided, vertical, horizontal }

    private var mode = Mode.idle
    private var candidate: (mode: Mode, count: Int)?
    private var lastSeen = 0.0
    private var wave = WaveDetector()
    private var waitsForRelease = false

    mutating func update(hands: [Hand], blobs: [SIMD2<Double>]? = nil, time: Double,
                         headIsTurning: Bool = false) -> [Event] {
        let near = hands.filter { $0.size >= Self.smallestHand }
        let tight = near.filter { $0.pinchGap < Self.tightPinch }
        let held = near.filter { $0.pinchGap < Self.loosePinch }
        switch mode {
        case .idle:
            if waitsForRelease {
                waitsForRelease = !held.isEmpty
                return []
            }
            return begin(pinching: tight, near: near, blobs: blobs, time: time, headIsTurning: headIsTurning)
        case .level(let kind, let anchor, let place):
            return adjust(kind, anchor, place, tight: tight, held: held, time: time, headIsTurning: headIsTurning)
        case .resize(let startGap, let startAngle):
            return resize(startGap, startAngle, held, time)
        case .scroll(let place, let anchor, let axis):
            return scroll(place, anchor, axis, tight: tight, held: held, time: time, headIsTurning: headIsTurning)
        }
    }

    private mutating func begin(pinching: [Hand], near: [Hand], blobs: [SIMD2<Double>]?, time: Double,
                                headIsTurning: Bool) -> [Event] {
        guard let wanted = Self.mode(for: pinching) else {
            candidate = nil
            guard !headIsTurning else {
                wave.forget()
                return []
            }
            return wave.update(near: near, blobs: blobs, time: time).map { [.swipe($0)] } ?? []
        }
        wave.forget()
        guard isSteady(wanted) else { return [] }
        mode = wanted
        lastSeen = time
        switch wanted {
        case .level(let level, _, _): return [.levelBegan(level)]
        case .scroll: return [.scrollBegan]
        default: return [.resizeBegan]
        }
    }

    private mutating func isSteady(_ wanted: Mode) -> Bool {
        let count = candidate.map { Self.sameKind($0.mode, wanted) && Self.isStill($0.mode, wanted) ? $0.count + 1 : 1 } ?? 1
        candidate = (wanted, count)
        guard count >= Self.framesToBegin else { return false }
        candidate = nil
        return true
    }

    private mutating func adjust(_ level: GlassesLevel, _ anchor: Double, _ place: SIMD2<Double>, tight: [Hand],
                                 held: [Hand], time: Double, headIsTurning: Bool) -> [Event] {
        if secondHandJoined(tight, time) { return [.levelEnded, .resizeBegan] }
        guard let hand = nearest(held, to: place) else {
            guard time - lastSeen > 0.25 else { return [] }
            mode = .idle
            wave.rest(until: time + 0.5)
            return [.levelEnded]
        }
        lastSeen = time
        let steps = headIsTurning ? 0 : Int((anchor - hand.pinchPoint.y) / Self.stepTravel)
        let moved = headIsTurning ? hand.pinchPoint.y : anchor - Double(steps) * Self.stepTravel
        mode = .level(level, anchor: moved, at: hand.pinchPoint)
        return steps == 0 ? [] : [.levelStep(level, steps)]
    }

    private mutating func scroll(_ place: SIMD2<Double>, _ anchor: SIMD2<Double>, _ axis: Axis, tight: [Hand],
                                 held: [Hand], time: Double, headIsTurning: Bool) -> [Event] {
        if secondHandJoined(tight, time) { return [.scrollEnded, .resizeBegan] }
        guard let hand = nearest(held, to: place) else {
            guard time - lastSeen > 0.25 else { return [] }
            mode = .idle
            wave.rest(until: time + 0.5)
            return [.scrollEnded]
        }
        lastSeen = time
        let point = hand.pinchPoint
        guard !headIsTurning else {
            mode = .scroll(at: point, anchor: point, axis: axis)
            return []
        }
        switch axis {
        case .undecided:
            let moved = point - anchor
            guard simd_length(moved) >= Self.axisTravel else {
                mode = .scroll(at: point, anchor: anchor, axis: .undecided)
                return []
            }
            let sideways = abs(moved.x) > abs(moved.y) * 1.5
            mode = .scroll(at: point, anchor: point, axis: sideways ? .horizontal : .vertical)
            return sideways ? [] : [.scroll(SIMD2(0, moved.y))]
        case .vertical:
            let travel = point.y - place.y
            guard abs(travel) >= 0.002 else { return [] }
            mode = .scroll(at: point, anchor: anchor, axis: .vertical)
            return [.scroll(SIMD2(0, travel))]
        case .horizontal:
            let steps = Int((point.x - anchor.x) / Self.zoomTravel)
            let moved = SIMD2(anchor.x + Double(steps) * Self.zoomTravel, anchor.y)
            mode = .scroll(at: point, anchor: moved, axis: .horizontal)
            return steps == 0 ? [] : [.pageZoom(steps)]
        }
    }

    private mutating func secondHandJoined(_ tight: [Hand], _ time: Double) -> Bool {
        guard tight.count >= 2, let next = Self.mode(for: tight) else {
            candidate = nil
            return false
        }
        guard isSteady(next) else { return false }
        mode = next
        lastSeen = time
        return true
    }

    private func nearest(_ hands: [Hand], to place: SIMD2<Double>) -> Hand? {
        hands.min { simd_distance($0.pinchPoint, place) < simd_distance($1.pinchPoint, place) }
    }

    private mutating func resize(_ startGap: Double, _ startAngle: Double, _ held: [Hand], _ time: Double) -> [Event] {
        guard held.count >= 2 else {
            guard time - lastSeen > 0.25 else { return [] }
            mode = .idle
            waitsForRelease = true
            wave.rest(until: time + 0.6)
            return [.resizeEnded]
        }
        lastSeen = time
        let span = Self.span(held)
        return [.resize(span.gap / startGap, turn: span.angle)]
    }

    private static func mode(for pinching: [Hand]) -> Mode? {
        if pinching.count >= 2 {
            let span = span(pinching)
            return span.gap > 0.05 ? .resize(startGap: span.gap, startAngle: span.angle) : nil
        }
        guard let point = pinching.first?.pinchPoint else { return nil }
        if point.x < edgeShare { return .level(.brightness, anchor: point.y, at: point) }
        if point.x > 1 - edgeShare { return .level(.volume, anchor: point.y, at: point) }
        return .scroll(at: point, anchor: point, axis: .undecided)
    }

    private static func span(_ hands: [Hand]) -> (gap: Double, angle: Double) {
        let pair = [hands[0].pinchPoint, hands[1].pinchPoint].sorted { $0.x < $1.x }
        let line = pair[1] - pair[0]
        return (simd_length(line), atan2(line.y, line.x))
    }

    private static func isStill(_ one: Mode, _ other: Mode) -> Bool {
        switch (one, other) {
        case (.level(_, _, let a), .level(_, _, let b)): abs(a.x - b.x) < 0.012
        default: true
        }
    }

    private static func sameKind(_ one: Mode, _ other: Mode) -> Bool {
        switch (one, other) {
        case (.level(let a, _, _), .level(let b, _, _)): a == b
        case (.resize, .resize), (.scroll, .scroll): true
        default: false
        }
    }
}
