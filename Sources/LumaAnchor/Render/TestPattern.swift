import AppKit
import Metal

/// Still image for judging sharpness and shimmer: 1 px lines, checkerboards,
/// small text and interface-like shapes. Every edge sits on a whole pixel.
enum TestPattern {
    static let size = (width: 1920, height: 1200)

    static func makeCanvas() -> BitmapCanvas? {
        guard let canvas = BitmapCanvas(width: size.width, height: size.height) else { return nil }
        canvas.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height), .black)
        drawFrame(canvas)
        drawLines(canvas, origin: CGPoint(x: 40, y: 70))
        drawCheckerboards(canvas, origin: CGPoint(x: 40, y: 420))
        drawText(canvas, origin: CGPoint(x: 700, y: 70))
        drawInterface(canvas, origin: CGPoint(x: 700, y: 700))
        drawGrid(canvas, rect: CGRect(x: 40, y: 760, width: 600, height: 400))
        return canvas
    }

    static func makeTexture(device: MTLDevice) -> MTLTexture? {
        makeCanvas()?.makeTexture(device: device)
    }

    private static let label = NSFont.systemFont(ofSize: 13, weight: .medium)
    private static let dim = NSColor(white: 0.6, alpha: 1)

    private static func drawFrame(_ canvas: BitmapCanvas) {
        let w = CGFloat(size.width), h = CGFloat(size.height)
        for rect in [CGRect(x: 0, y: 0, width: w, height: 1), CGRect(x: 0, y: h - 1, width: w, height: 1),
                     CGRect(x: 0, y: 0, width: 1, height: h), CGRect(x: w - 1, y: 0, width: 1, height: h)] {
            canvas.fill(rect, .white)
        }
        canvas.fill(CGRect(x: w / 2, y: h / 2 - 12, width: 1, height: 24), .red)
        canvas.fill(CGRect(x: w / 2 - 12, y: h / 2, width: 24, height: 1), .red)
        canvas.text("LumaAnchor test pattern  1920 x 1200", at: CGPoint(x: 40, y: 24), font: label, color: dim)
    }

    /// Bands of 1 px lines with growing gaps, horizontal and vertical.
    private static func drawLines(_ canvas: BitmapCanvas, origin: CGPoint) {
        canvas.text("1 px lines, gap 1 / 2 / 3 / 4 px", at: origin, font: label, color: dim)
        var x = origin.x
        let top = origin.y + 28
        for gap in 1...4 {
            for i in stride(from: 0, to: 140, by: gap + 1) {
                canvas.fill(CGRect(x: x + CGFloat(i), y: top, width: 1, height: 140), .white)
            }
            for i in stride(from: 0, to: 140, by: gap + 1) {
                canvas.fill(CGRect(x: x, y: top + 160 + CGFloat(i), width: 140, height: 1), .white)
            }
            x += 156
        }
    }

    private static func drawCheckerboards(_ canvas: BitmapCanvas, origin: CGPoint) {
        canvas.text("Checkerboard, cell 1 / 2 / 4 / 8 px", at: origin, font: label, color: dim)
        var x = Int(origin.x)
        let top = Int(origin.y) + 28
        for cell in [1, 2, 4, 8] {
            for row in 0..<(280 / cell) {
                for column in 0..<(144 / cell) where (row + column) % 2 == 0 {
                    canvas.fill(CGRect(x: x + column * cell, y: top + row * cell, width: cell, height: cell), .white)
                }
            }
            x += 156
        }
    }

    private static func drawText(_ canvas: BitmapCanvas, origin: CGPoint) {
        let sample = "Sphinx of black quartz, judge my vow 0123456789 {}[]()<>=+-*/ il1I O0"
        var y = origin.y
        for points in [9, 10, 11, 12, 13, 14, 16, 18, 22] {
            let size = CGFloat(points)
            canvas.text("\(points) pt", at: CGPoint(x: origin.x, y: y), font: label, color: dim)
            canvas.text(sample, at: CGPoint(x: origin.x + 56, y: y), font: .systemFont(ofSize: size))
            y += (size * 1.5).rounded()
            canvas.text(sample, at: CGPoint(x: origin.x + 56, y: y),
                        font: .monospacedSystemFont(ofSize: size, weight: .regular))
            y += (size * 1.5).rounded() + 8
        }
        let panel = CGRect(x: origin.x + 56, y: y, width: 1000, height: 44)
        canvas.fill(panel, .white)
        canvas.text(sample, at: CGPoint(x: panel.minX + 12, y: panel.minY + 14), font: .systemFont(ofSize: 12),
                    color: .black)
    }

    /// Shapes with the proportions of ordinary controls: 1 px borders, rounded corners, rows.
    private static func drawInterface(_ canvas: BitmapCanvas, origin: CGPoint) {
        canvas.text("Interface elements", at: origin, font: label, color: dim)
        let panel = CGRect(x: origin.x, y: origin.y + 28, width: 1160, height: 420)
        canvas.fill(panel, NSColor(white: 0.12, alpha: 1))
        canvas.draw {
            let accent = NSColor(srgbRed: 0.04, green: 0.52, blue: 1, alpha: 1)
            for index in 0..<4 {
                let button = NSRect(x: panel.minX + 24 + CGFloat(index) * 132, y: panel.minY + 24, width: 116, height: 28)
                let path = NSBezierPath(roundedRect: button, xRadius: 6, yRadius: 6)
                (index == 0 ? accent : NSColor(white: 0.26, alpha: 1)).setFill()
                path.fill()
                NSAttributedString(string: "Button \(index + 1)", attributes: [
                    .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white,
                ]).draw(at: NSPoint(x: button.minX + 30, y: button.minY + 6))
            }
            let field = NSRect(x: panel.minX + 24.5, y: panel.minY + 76.5, width: 400, height: 26)
            NSColor(white: 0.5, alpha: 1).setStroke()
            let outline = NSBezierPath(roundedRect: field, xRadius: 5, yRadius: 5)
            outline.lineWidth = 1
            outline.stroke()
            NSAttributedString(string: "Text field", attributes: [
                .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(white: 0.55, alpha: 1),
            ]).draw(at: NSPoint(x: field.minX + 8, y: field.minY + 5))
        }
        for row in 0..<10 {
            let y = panel.minY + 128 + CGFloat(row) * 28
            canvas.fill(CGRect(x: panel.minX + 24, y: y + 27, width: panel.width - 48, height: 1),
                        NSColor(white: 0.3, alpha: 1))
            canvas.text("Row \(row + 1)", at: CGPoint(x: panel.minX + 32, y: y + 6), font: .systemFont(ofSize: 12))
            canvas.text(String(format: "%05d", (row + 1) * 1234), at: CGPoint(x: panel.minX + 320, y: y + 6),
                        font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular), color: dim)
        }
    }

    private static func drawGrid(_ canvas: BitmapCanvas, rect: CGRect) {
        canvas.text("Grid, 20 px pitch", at: CGPoint(x: rect.minX, y: rect.minY - 28), font: label, color: dim)
        for x in stride(from: rect.minX, through: rect.maxX, by: 20) {
            canvas.fill(CGRect(x: x, y: rect.minY, width: 1, height: rect.height + 1), NSColor(white: 0.7, alpha: 1))
        }
        for y in stride(from: rect.minY, through: rect.maxY, by: 20) {
            canvas.fill(CGRect(x: rect.minX, y: y, width: rect.width + 1, height: 1), NSColor(white: 0.7, alpha: 1))
        }
    }
}
