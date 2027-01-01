import Foundation
import simd

struct HandGestures {
    enum Event: Equatable {
        case levelBegan(GlassesLevel), levelStep(GlassesLevel, Int), levelEnded
        case resizeBegan, resize(Double), resizeEnded
        case scrollBegan, scroll(SIMD2<Double>), scrollEnded
        case swipe(Int)
    }

    static let smallestHand = 0.09
    static let edgeShare = 0.3
    static let stepTravel = 0.045
    static let swipeTravel = 0.22
    static let swipeSeconds = 0.6
    private static let tightPinch = 0.25
    private static let loosePinch = 0.45
    private static let framesToBegin = 3
    private static let largestJump = 0.4

    private enum Mode: Equatable {
        case idle
        case level(GlassesLevel, anchor: Double, at: SIMD2<Double>)
        case resize(startGap: Double)
        case scroll(at: SIMD2<Double>)
    }

    private var mode = Mode.idle
    private var candidate: (mode: Mode, count: Int)?
    private var lastSeen = 0.0
    private var trail: [(time: Double, centre: SIMD2<Double>)] = []
    private var quietUntil = 0.0
    private var waitsForRelease = false

    mutating func update(hands: [Hand], time: Double, headIsTurning: Bool = false) -> [Event] {
        let near = hands.filter { $0.size >= Self.smallestHand }
        let tight = near.filter { $0.pinchGap < Self.tightPinch }
        let held = near.filter { $0.pinchGap < Self.loosePinch }
        switch mode {
        case .idle:
            if waitsForRelease {
                waitsForRelease = !held.isEmpty
                return []
            }
            return begin(pinching: tight, near: near, time: time, headIsTurning: headIsTurning)
        case .level(let kind, let anchor, let place):
            return adjust(kind, anchor, place, tight: tight, held: held, time: time, headIsTurning: headIsTurning)
        case .resize(let startGap):
            return resize(startGap, held, time)
        case .scroll(let place):
            return scroll(place, tight: tight, held: held, time: time, headIsTurning: headIsTurning)
        }
    }

    private mutating func begin(pinching: [Hand], near: [Hand], time: Double, headIsTurning: Bool) -> [Event] {
        guard let wanted = Self.mode(for: pinching) else {
            candidate = nil
            return headIsTurning ? forgetSwipe() : swipe(near: near, time: time)
        }
        trail = []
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
        let count = candidate.map { Self.sameKind($0.mode, wanted) ? $0.count + 1 : 1 } ?? 1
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
            return [.levelEnded]
        }
        lastSeen = time
        let steps = headIsTurning ? 0 : Int((anchor - hand.pinchPoint.y) / Self.stepTravel)
        let moved = headIsTurning ? hand.pinchPoint.y : anchor - Double(steps) * Self.stepTravel
        mode = .level(level, anchor: moved, at: hand.pinchPoint)
        return steps == 0 ? [] : [.levelStep(level, steps)]
    }

    private mutating func scroll(_ place: SIMD2<Double>, tight: [Hand], held: [Hand], time: Double,
                                 headIsTurning: Bool) -> [Event] {
        if secondHandJoined(tight, time) { return [.scrollEnded, .resizeBegan] }
        guard let hand = nearest(held, to: place) else {
            guard time - lastSeen > 0.25 else { return [] }
            mode = .idle
            return [.scrollEnded]
        }
        lastSeen = time
        let travel = hand.pinchPoint - place
        mode = .scroll(at: hand.pinchPoint)
        return headIsTurning || simd_length(travel) < 0.002 ? [] : [.scroll(travel)]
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

    private mutating func resize(_ startGap: Double, _ held: [Hand], _ time: Double) -> [Event] {
        guard held.count >= 2 else {
            guard time - lastSeen > 0.25 else { return [] }
            mode = .idle
            waitsForRelease = true
            quietUntil = time + 0.6
            return [.resizeEnded]
        }
        lastSeen = time
        return [.resize(simd_distance(held[0].pinchPoint, held[1].pinchPoint) / startGap)]
    }

    private mutating func forgetSwipe() -> [Event] {
        trail = []
        return []
    }

    private mutating func swipe(near: [Hand], time: Double) -> [Event] {
        trail.removeAll { time - $0.time > Self.swipeSeconds }
        guard time >= quietUntil, near.count <= 1, near.allSatisfy({ $0.pinchGap > 0.35 }) else { return forgetSwipe() }
        guard let centre = near.first?.centre else { return [] }
        if let last = trail.last, simd_distance(last.centre, centre) > Self.largestJump { trail = [] }
        trail.append((time, centre))
        guard let first = trail.first, trail.count >= 3 else { return [] }
        let travel = centre - first.centre
        guard abs(travel.x) >= Self.swipeTravel, abs(travel.y) < abs(travel.x) / 2 else { return [] }
        trail = []
        quietUntil = time + 0.8
        return [.swipe(travel.x < 0 ? -1 : 1)]
    }

    private static func mode(for pinching: [Hand]) -> Mode? {
        if pinching.count >= 2 {
            let gap = simd_distance(pinching[0].pinchPoint, pinching[1].pinchPoint)
            return gap > 0.05 ? .resize(startGap: gap) : nil
        }
        guard let point = pinching.first?.pinchPoint else { return nil }
        if point.x < edgeShare { return .level(.brightness, anchor: point.y, at: point) }
        if point.x > 1 - edgeShare { return .level(.volume, anchor: point.y, at: point) }
        return .scroll(at: point)
    }

    private static func sameKind(_ one: Mode, _ other: Mode) -> Bool {
        switch (one, other) {
        case (.level(let a, _, _), .level(let b, _, _)): a == b
        case (.resize, .resize), (.scroll, .scroll): true
        default: false
        }
    }
}
