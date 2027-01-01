import CoreImage
import CoreVideo
import Metal
import os

final class FrameRecorder {
    struct Target {
        let texture: MTLTexture
        fileprivate let owner: CVMetalTexture
        fileprivate let buffer: CVPixelBuffer
        fileprivate let time: CFTimeInterval
        fileprivate let isStill: Bool
        fileprivate let movie: MovieFile?
    }

    enum Saved {
        case still(URL), movie(URL)
    }

    private struct State {
        var stillRequested = false
        var movie: MovieFile?
        var microphone: MicrophoneFeed?
        var nextMovieFrame: CFTimeInterval = 0
        var pool: CVPixelBufferPool?
        var poolSize = (width: 0, height: 0)
    }

    private static let mostBuffersInFlight = 30

    var onResult: ((Result<Saved, Error>) -> Void)?

    private let cache: CVMetalTextureCache
    private let folder: URL?
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private let movies = DispatchQueue(label: "windhover.capture-movies", qos: .userInitiated)
    private let stills = DispatchQueue(label: "windhover.capture-stills", qos: .utility)
    private let unsaved = DispatchGroup()
    private let images = CIContext()

    init?(device: MTLDevice, folder: URL? = nil) {
        self.folder = folder
        var cache: CVMetalTextureCache?
        let usage = MTLTextureUsage([.renderTarget, .shaderRead]).rawValue
        CVMetalTextureCacheCreate(nil, nil, device, [kCVMetalTextureUsage: usage] as CFDictionary, &cache)
        guard let cache else { return nil }
        self.cache = cache
    }

    var isRecording: Bool { state.withLock { $0.movie != nil } }

    func takeStill() {
        state.withLock { $0.stillRequested = true }
    }

    @discardableResult
    func startRecording(width: Int, height: Int, withSound: Bool = false) throws -> Bool {
        let microphone = withSound ? MicrophoneFeed() : nil
        let movie = try MovieFile(url: file("mov"), width: width, height: height,
                                  soundChannels: microphone?.channels ?? 0)
        microphone?.onSamples = { [movies, weak movie] samples in
            movies.async { movie?.append(sound: samples) }
        }
        if movie.hasSound { microphone?.start() }
        state.withLock {
            $0.movie = movie
            $0.microphone = movie.hasSound ? microphone : nil
            $0.nextMovieFrame = 0
        }
        return movie.hasSound
    }

    func stopRecording() {
        state.withLock { $0.stillRequested = false }
        if let movie = takeMovie(onlyIf: nil) { close(movie) }
    }

    func waitUntilSaved(seconds: Double) {
        _ = unsaved.wait(timeout: .now() + seconds)
    }

    private func close(_ movie: MovieFile) {
        unsaved.enter()
        movies.async { [self] in
            movie.close { [self] error in
                report(error.map { .failure($0) } ?? .success(.movie(movie.url)))
                unsaved.leave()
            }
        }
    }

    private func abandonIfFailed(_ movie: MovieFile) {
        if movie.failure != nil, let failed = takeMovie(onlyIf: movie) { close(failed) }
    }

    private func takeMovie(onlyIf wanted: MovieFile?) -> MovieFile? {
        state.withLock { state in
            guard let movie = state.movie, wanted == nil || wanted === movie else { return nil }
            state.movie = nil
            state.microphone?.stop()
            state.microphone = nil
            return movie
        }
    }

    func target(width: Int, height: Int, now: CFTimeInterval) -> Target? {
        let wanted = state.withLock { state -> (still: Bool, movie: MovieFile?, pool: CVPixelBufferPool?) in
            let still = state.stillRequested
            let due = state.movie != nil && now >= state.nextMovieFrame - 0.002
            guard still || due else { return (false, nil, nil) }
            state.stillRequested = false
            if due {
                let step = 1 / MovieFile.framesPerSecond
                state.nextMovieFrame = state.nextMovieFrame + step < now ? now + step : state.nextMovieFrame + step
            }
            if state.pool == nil || state.poolSize != (width, height) {
                state.pool = Self.makePool(width: width, height: height)
                state.poolSize = (width, height)
            }
            return (still, due ? state.movie : nil, state.pool)
        }
        guard let pool = wanted.pool else { return nil }
        var buffer: CVPixelBuffer?
        let limit = [kCVPixelBufferPoolAllocationThresholdKey: Self.mostBuffersInFlight] as CFDictionary
        CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool, limit, &buffer)
        var owner: CVMetalTexture?
        if let buffer {
            CVMetalTextureCacheCreateTextureFromImage(nil, cache, buffer, nil, Renderer.pixelFormat, width, height, 0,
                                                      &owner)
        }
        guard let buffer, let owner, let texture = CVMetalTextureGetTexture(owner) else {
            if wanted.still { report(.failure(CaptureFileError.cannotWrite(CaptureFolder.url))) }
            return nil
        }
        return Target(texture: texture, owner: owner, buffer: buffer, time: now, isStill: wanted.still,
                      movie: wanted.movie)
    }

    func finish(_ target: Target) {
        if let movie = target.movie {
            movies.async { [self] in
                movie.append(target.buffer, at: target.time)
                abandonIfFailed(movie)
            }
        }
        guard target.isStill else { return }
        unsaved.enter()
        stills.async { [self] in
            defer { unsaved.leave() }
            let url = file("png")
            let colours = CGColorSpace(name: CGColorSpace.sRGB)!
            let image = CIImage(cvPixelBuffer: target.buffer, options: [.colorSpace: colours])
            do {
                try images.writePNGRepresentation(of: image, to: url, format: .BGRA8, colorSpace: colours)
                report(.success(.still(url)))
            } catch {
                report(.failure(CaptureFileError.cannotWrite(url)))
            }
        }
    }

    private func file(_ fileExtension: String) -> URL {
        CaptureFolder.freeFile(in: folder ?? CaptureFolder.url, fileExtension: fileExtension)
    }

    private func report(_ result: Result<Saved, Error>) {
        DispatchQueue.main.async { [self] in onResult?(result) }
    }

    private static func makePool(width: Int, height: Int) -> CVPixelBufferPool? {
        let attributes: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: width,
            kCVPixelBufferHeightKey: height,
            kCVPixelBufferMetalCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
        return pool
    }
}
