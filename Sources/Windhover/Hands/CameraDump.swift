import CoreVideo
import os
import QuartzCore

final class CameraDump {
    private struct State {
        var wanted: URL?
        var file: MovieFile?
    }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    func open(at url: URL) {
        state.withLockUnchecked { $0.wanted = url }
    }

    func close() {
        let finished = state.withLockUnchecked { current -> MovieFile? in
            defer { current = State() }
            return current.file
        }
        finished?.close { _ in }
    }

    func add(_ picture: CVPixelBuffer) {
        state.withLockUnchecked { current in
            guard let url = current.wanted else { return }
            if current.file == nil {
                current.file = try? MovieFile(url: url, width: CVPixelBufferGetWidth(picture),
                                              height: CVPixelBufferGetHeight(picture))
            }
            current.file?.append(picture, at: CACurrentMediaTime())
        }
    }
}
