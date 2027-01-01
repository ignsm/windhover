import Foundation

struct HandSession {
    var gestures = HandGestures()
    var log = HandLog()
    var heldLevel: GlassesLevel?
    var shownLevel: LevelBar.Level?
    var pendingSteps = 0
    var zoomAtGrab: Double?
    var zoomPreview: Double?
    var tiltAtGrab: Double?
    var tiltPreview: Double?
    var turnSmoothed: Double?
    var turnAtGrab: Double?
    var isTurning = false
    var scrollRemainder = SIMD2<Double>(0, 0)
    var hidesLevel: Task<Void, Never>?
}
