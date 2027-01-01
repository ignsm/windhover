import CoreGraphics

enum MainScreenSource: String, Codable, CaseIterable {
    case macCopy, separate
}

enum SeparateScreen {
    static let shares = [1.0, 0.9, 0.8, 0.7, 0.6, 0.5]
    static let panel = CGSize(width: 1920, height: 1200)

    static func share(nearest wanted: Double) -> Double {
        shares.min { abs($0 - wanted) < abs($1 - wanted) } ?? 1
    }

    static func size(share: Double, panel: CGSize = panel) -> CGSize {
        CGSize(width: even(panel.width * share), height: even(panel.height * share))
    }

    static func sizes(panel: CGSize = panel) -> [CGSize] {
        shares.map { size(share: $0, panel: panel) }
    }

    private static func even(_ length: Double) -> Double {
        (length / 2).rounded() * 2
    }
}
