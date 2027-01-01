import AppKit
import Metal
import os
import QuartzCore

final class AimMark {
    struct Aim {
        var place: SIMD2<Double>
        var heightShare: Double
        var stage: HandGestures.Stage
        var time = CACurrentMediaTime()
    }

    private static let size = 44
    private static let staleSeconds = 0.3

    private let textures: [MTLTexture]
    private let shown = OSAllocatedUnfairLock<Aim?>(initialState: nil)

    init?(device: MTLDevice) {
        let stages: [HandGestures.Stage] = [.aiming, .pressed, .dragging]
        textures = stages.compactMap { Self.draw($0)?.makeTexture(device: device) }
        guard textures.count == stages.count else { return nil }
    }

    func show(_ aim: Aim?) {
        shown.withLock { $0 = aim }
    }

    func texture(on map: PointerMap) -> (texture: MTLTexture, origin: SIMD2<Float>)? {
        guard let aim = shown.withLock({ $0 }), CACurrentMediaTime() - aim.time < Self.staleSeconds else { return nil }
        let pixel = map.pixel(camera: aim.place, heightShare: aim.heightShare) - Double(Self.size) / 2
        let index = switch aim.stage {
        case .aiming: 0
        case .pressed: 1
        case .dragging: 2
        }
        return (textures[index], SIMD2(Float(pixel.x.rounded()), Float(pixel.y.rounded())))
    }

    private static func draw(_ stage: HandGestures.Stage) -> BitmapCanvas? {
        guard let canvas = BitmapCanvas(width: size, height: size) else { return nil }
        canvas.clear()
        let context = canvas.context
        let centre = CGFloat(size) / 2
        func circle(_ radius: CGFloat) -> CGRect {
            CGRect(x: centre - radius, y: centre - radius, width: radius * 2, height: radius * 2)
        }
        context.setStrokeColor(NSColor(white: 0, alpha: 0.55).cgColor)
        context.setLineWidth(5)
        context.strokeEllipse(in: circle(13))
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(2.5)
        context.strokeEllipse(in: circle(13))
        switch stage {
        case .aiming: break
        case .pressed:
            context.setFillColor(NSColor.white.cgColor)
            context.fillEllipse(in: circle(5))
        case .dragging:
            context.setFillColor(NSColor.systemBlue.cgColor)
            context.fillEllipse(in: circle(10))
        }
        return canvas
    }
}
