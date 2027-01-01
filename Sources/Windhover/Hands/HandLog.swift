import Foundation

final class HandLog {
    private var file: FileHandle?
    private(set) var url: URL?

    var isOpen: Bool { file != nil }

    func open() {
        guard file == nil, let logs = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else {
            return
        }
        let folder = logs.appendingPathComponent("Logs/Windhover", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let place = folder.appendingPathComponent(CaptureFolder.name(at: Date(), fileExtension: "hands.log"))
        FileManager.default.createFile(atPath: place.path, contents: nil)
        file = try? FileHandle(forWritingTo: place)
        url = place
    }

    func close() {
        try? file?.close()
        file = nil
    }

    func note(time: Double, headSpeed: Float, hands: [Hand], blobs: [SIMD2<Double>], events: [HandGestures.Event], state: String) {
        guard let file else { return }
        let seen = hands.map {
            String(format: "(x %.2f y %.2f size %.3f gap %.2f open %d fingers %@)", $0.pinchPoint.x, $0.pinchPoint.y,
                   $0.size, $0.pinchGap, $0.isOpen ? 1 : 0, $0.fingers.map { String($0.count) }.joined())
        }.joined(separator: " ")
        let line = String(format: "%.3f head %.2f %@ blobs %@ hands %d %@ events %@\n", time, headSpeed, state,
                          blobs.map { String(format: "%.2f,%.2f", $0.x, $0.y) }.joined(separator: ";"), hands.count, seen,
                          events.isEmpty ? "-" : "\(events)")
        try? file.write(contentsOf: Data(line.utf8))
    }
}
