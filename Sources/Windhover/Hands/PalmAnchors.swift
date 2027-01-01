import simd

enum PalmAnchors {
    struct Layer {
        var stride: Int
        var anchorsPerCell: Int
    }

    static let layers = [Layer(stride: 8, anchorsPerCell: 2), Layer(stride: 16, anchorsPerCell: 6)]

    static func centres(inputSide: Int, layers: [Layer] = layers) -> [SIMD2<Double>] {
        layers.flatMap { layer -> [SIMD2<Double>] in
            let cells = (inputSide + layer.stride - 1) / layer.stride
            return (0..<cells * cells).flatMap { cell in
                let centre = (SIMD2(Double(cell % cells), Double(cell / cells)) + 0.5) / Double(cells)
                return repeatElement(centre, count: layer.anchorsPerCell)
            }
        }
    }
}
