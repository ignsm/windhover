import Foundation
import simd

struct HandGestures {
    enum Event: Equatable {
        case levelBegan(GlassesLevel), levelStep(GlassesLevel, Int), levelEnded
        case resizeBegan, resize(Double), resizeEnded
        case swipe(Int)
    }

    static let smallestHand = 0.09
    static let edgeShare = 0.38
    static let stepTravel = 0.045
    static let swipeTravel = 0.3
    static let swipeSeconds = 0.4

    private enum Mode: Equatable {
        case idle
        case level(GlassesLevel, anchor: Double, at: SIMD2<Double>)
        case resize(startGap: Double)
    }

    private var mode = Mode.idle
    private var candidate: (mode: Mode, count: Int)?
    private var lastSeen = 0.0
    private var trail: [(time: Double, centre: SIMD2<Double>)] = []
    private var quietUntil = 0.0

    var isBusy: Bool { mode != .idle }

    mutating func update(hands: [Hand], time: Double) -> [Event] {
        let near = hands.filter { $0.size >= Self.smallestHand }
        let limit = mode == .idle ? 0.25 : 0.45
        let pinching = near.filter { $0.pinchGap < limit }
        switch mode {
        case .idle: return begin(pinching: pinching, near: near, time: time)
        case .level(let kind, let anchor, let place): return adjust(kind, anchor, place, pinching, time)
        case .resize(let startGap): return resize(startGap, pinching, time)
        }
    }

    private mutating func begin(pinching: [Hand], near: [Hand], time: Double) -> [Event] {
        guard let wanted = Self.mode(for: pinching) else {
            candidate = nil
            return swipe(near: near, time: time)
        }
        trail = []
        let count = candidate.map { Self.sameKind($0.mode, wanted) ? $0.count + 1 : 1 } ?? 1
        candidate = (wanted, count)
        guard count >= 2 else { return [] }
        candidate = nil
        mode = wanted
        lastSeen = time
        if case .level(let level, _, _) = wanted { return [.levelBegan(level)] }
        return [.resizeBegan]
    }

    private mutating func adjust(_ level: GlassesLevel, _ anchor: Double, _ place: SIMD2<Double>, _ pinching: [Hand],
                                _ time: Double) -> [Event] {
        if pinching.count >= 2, let next = Self.mode(for: pinching) {
            mode = next
            lastSeen = time
            return [.levelEnded, .resizeBegan]
        }
        guard let hand = pinching.min(by: {
            simd_distance($0.pinchPoint, place) < simd_distance($1.pinchPoint, place)
        }) else {
            guard time - lastSeen > 0.25 else { return [] }
            mode = .idle
            return [.levelEnded]
        }
        lastSeen = time
        let steps = Int((anchor - hand.pinchPoint.y) / Self.stepTravel)
        mode = .level(level, anchor: anchor - Double(steps) * Self.stepTravel, at: hand.pinchPoint)
        return steps == 0 ? [] : [.levelStep(level, steps)]
    }

    private mutating func resize(_ startGap: Double, _ pinching: [Hand], _ time: Double) -> [Event] {
        guard pinching.count >= 2 else {
            guard time - lastSeen > 0.25 else { return [] }
            mode = .idle
            quietUntil = time + 0.6
            return [.resizeEnded]
        }
        lastSeen = time
        return [.resize(simd_distance(pinching[0].pinchPoint, pinching[1].pinchPoint) / startGap)]
    }

    private mutating func swipe(near: [Hand], time: Double) -> [Event] {
        guard time >= quietUntil, near.count == 1, near[0].isOpen else {
            trail = []
            return []
        }
        trail.append((time, near[0].centre))
        trail.removeAll { time - $0.time > Self.swipeSeconds }
        guard let first = trail.first, let last = trail.last else { return [] }
        let travel = last.centre - first.centre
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
        return nil
    }

    private static func sameKind(_ one: Mode, _ other: Mode) -> Bool {
        switch (one, other) {
        case (.level(let a, _, _), .level(let b, _, _)): a == b
        case (.resize, .resize): true
        default: false
        }
    }
}
