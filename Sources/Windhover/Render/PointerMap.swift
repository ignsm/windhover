import CoreGraphics
import simd

struct PointerMap {
    struct Screen {
        var mapping: ScreenMapping
        var textureSize: SIMD2<Double>
        var displayID: CGDirectDisplayID
    }

    var screens: [Screen] = []
    var displaySize = SIMD2<Double>(1920, 1200)

    func pixel(camera place: SIMD2<Double>, heightShare: Double) -> SIMD2<Double> {
        let display = displaySize.x / displaySize.y
        let camera = 1 / max(heightShare, 1e-6)
        let share = camera > display ? SIMD2(display / camera, 1) : SIMD2(1, camera / display)
        return (place - (SIMD2(1, 1) - share) / 2) / share * displaySize
    }

    func desktopPoint(camera place: SIMD2<Double>, heightShare: Double) -> CGPoint? {
        let pixel = pixel(camera: place, heightShare: heightShare)
        for screen in screens where screen.mapping.isVisible {
            let h = screen.mapping.matrix * SIMD3(pixel.x, pixel.y, 1)
            guard h.z > 0 else { continue }
            let share = SIMD2(h.x, h.y) / h.z / screen.textureSize
            guard share.x >= 0, share.y >= 0, share.x < 1, share.y < 1 else { continue }
            let bounds = CGDisplayBounds(screen.displayID)
            return CGPoint(x: bounds.minX + share.x * bounds.width, y: bounds.minY + share.y * bounds.height)
        }
        return nil
    }
}
