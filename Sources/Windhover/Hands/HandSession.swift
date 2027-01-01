import Foundation

struct HandSession {
    var gestures = HandGestures()
    var level: HandsLayer.Level?
    var pendingSteps = 0
    var zoomAtGrab: Double?
    var hidesLevel: Task<Void, Never>?
}
