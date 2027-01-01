import CoreGraphics
import Foundation

struct HandSession {
    var gestures = HandGestures()
    var log = HandLog()
    var heightShare = 0.625
    var zoomAtGrab: Double?
    var zoomPreview: Double?
    var tiltAtGrab: Double?
    var tiltPreview: Double?
    var turnSmoothed: Double?
    var turnAtGrab: Double?
    var isTurning = false
    var scrollRemainder = SIMD2<Double>(0, 0)
    var dragPoint: CGPoint?
    var lastClick: (time: Double, point: CGPoint)?
}
