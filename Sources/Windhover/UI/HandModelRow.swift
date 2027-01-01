import SwiftUI

struct HandModelRow: View {
    let store: HandModelStore

    var body: some View {
        LabeledContent {
            switch store.state {
            case .missing: Button("Download", action: store.download)
            case .downloading(let share): ProgressView(value: share).frame(width: 120)
            case .ready: Button("Remove", action: store.remove)
            case .failed: Button("Try Again", action: store.download)
            }
        } label: {
            Text("Hand model")
            Text(detail).foregroundStyle(isFailed ? .red : .secondary)
        }
    }

    private var isFailed: Bool {
        if case .failed = store.state { return true }
        return false
    }

    private var detail: String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(HandModelFile.totalBytes), countStyle: .file)
        switch store.state {
        case .missing: return "Gestures need it. A \(size) download, kept on this Mac."
        case .downloading: return "Downloading \(size)…"
        case .ready: return "Installed, \(size). It runs on this Mac; the camera picture never leaves it."
        case .failed(let reason): return "Could not download: \(reason)"
        }
    }
}
