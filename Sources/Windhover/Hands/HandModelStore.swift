import CoreML
import CryptoKit
import Foundation

@MainActor
@Observable
final class HandModelStore {
    enum State: Equatable {
        case missing
        case downloading(Double)
        case ready
        case failed(String)
    }

    enum Failure: Error {
        case damaged(String)
        case noAddress
    }

    nonisolated static var folder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Windhover/HandModels/1", isDirectory: true)
    }

    nonisolated static var isInstalled: Bool {
        HandModelFile.models.allSatisfy {
            FileManager.default.fileExists(atPath: folder.appendingPathComponent("\($0).mlmodelc").path)
        }
    }

    private(set) var state: State = HandModelStore.isInstalled ? .ready : .missing
    var onChange: (() -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?

    func download() {
        guard task == nil, state != .ready else { return }
        state = .downloading(0)
        task = Task {
            do {
                try await fetch()
                state = .ready
            } catch {
                state = .failed(error is Failure ? "The downloaded files are damaged" : error.localizedDescription)
            }
            task = nil
            onChange?()
        }
    }

    func remove() {
        task?.cancel()
        task = nil
        try? FileManager.default.removeItem(at: Self.folder)
        state = .missing
        onChange?()
    }

    private func fetch() async throws {
        guard let release = HandModelFile.release else { throw Failure.noAddress }
        let files = FileManager.default
        let work = files.temporaryDirectory.appendingPathComponent("windhover-hand-models-\(UUID().uuidString)")
        defer { try? files.removeItem(at: work) }
        var done = 0
        for file in HandModelFile.all {
            let (temporary, _) = try await URLSession.shared.download(from: release.appendingPathComponent(file.asset))
            let data = try Data(contentsOf: temporary)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest == file.sha256 else { throw Failure.damaged(file.asset) }
            let place = work.appendingPathComponent("\(file.model).mlpackage").appendingPathComponent(file.path)
            try files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: place)
            done += file.bytes
            state = .downloading(Double(done) / Double(HandModelFile.totalBytes))
        }
        try files.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        for model in HandModelFile.models {
            let compiled = try await MLModel.compileModel(at: work.appendingPathComponent("\(model).mlpackage"))
            let place = Self.folder.appendingPathComponent("\(model).mlmodelc")
            try? files.removeItem(at: place)
            try files.moveItem(at: compiled, to: place)
        }
    }
}
