import Foundation

struct HandSession {
    var gestures = HandGestures()
    var heldLevel: GlassesLevel?
    var shownLevel: LevelBar.Level?
    var pendingSteps = 0
    var zoomAtGrab: Double?
    var zoomPreview: Double?
    var hidesLevel: Task<Void, Never>?
}
