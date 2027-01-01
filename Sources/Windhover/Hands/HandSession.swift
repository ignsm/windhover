import CoreGraphics
import Foundation

struct HandSession {
    var gestures = HandGestures()
    var log = HandLog()
    var heightShare = 0.625
    var zoomScale: Double?
    var scrollRemainder = SIMD2<Double>(0, 0)
    var dragPoint: CGPoint?
    var dragStart: CGPoint?
    var lastClick: (time: Double, point: CGPoint)?
}
