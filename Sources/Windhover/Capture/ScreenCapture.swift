import CoreMedia
import Metal
import os
import QuartzCore
import ScreenCaptureKit

final class ScreenCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    struct Options: Equatable {
        var displayID: CGDirectDisplayID
        var nativeScale: Bool
        var showCursor: Bool
        var framesPerSecond: Int
    }

    private struct State {
        var frame: SurfaceFrame?
        var frameCount = 0
        var lastFrameTime = 0.0
        var pointSize = SIMD2<Double>(1, 1)
        var displayID: CGDirectDisplayID = 0
        var source: ObjectIdentifier?
    }

    private let device: MTLDevice
    private let queue = DispatchQueue(label: "windhover.capture", qos: .userInteractive)
    private let state = OSAllocatedUnfairLock(initialState: State())
    @MainActor private var stream: SCStream?
    @MainActor private var display: SCDisplay?
    @MainActor private var startingStream: SCStream?
    @MainActor private var startingStreamDied = false
    @MainActor private var lastOperation: Task<Void, Never>?
    @MainActor private(set) var options: Options?
    @MainActor var onStop: (() -> Void)?

    init(device: MTLDevice) {
        self.device = device
    }

    @MainActor var isRunning: Bool { stream != nil }
    var latestFrame: SurfaceFrame? { state.withLockUnchecked { $0.frame } }
    var pointSize: SIMD2<Double> { state.withLockUnchecked { $0.pointSize } }
    var displayID: CGDirectDisplayID { state.withLockUnchecked { $0.displayID } }
    var lastFrameTime: Double { state.withLockUnchecked { $0.lastFrameTime } }

    func takeFrameCount() -> Int {
        state.withLockUnchecked { current in
            defer { current.frameCount = 0 }
            return current.frameCount
        }
    }

    @MainActor
    func apply(_ options: Options) async throws {
        try await serially { try await self.applyNow(options) }
    }

    @MainActor
    func restart() async throws {
        try await serially {
            guard let options = self.options, let stalled = self.stream else { return }
            self.forgetStream()
            self.state.withLockUnchecked { $0.source = nil }
            Task { try? await stalled.stopCapture() }
            try await self.startNow(options)
        }
    }

    @MainActor
    func stop() async {
        try? await serially { await self.stopNow() }
    }

    @MainActor
    private func serially(_ operation: @escaping @MainActor () async throws -> Void) async throws {
        let previous = lastOperation
        let task = Task { @MainActor in
            await previous?.value
            try await operation()
        }
        lastOperation = Task { _ = await task.result }
        try await task.value
    }

    @MainActor
    private func applyNow(_ options: Options) async throws {
        guard self.options != options else { return }
        guard let stream, let display, self.options?.displayID == options.displayID else {
            try await startNow(options)
            return
        }
        try await stream.updateConfiguration(configuration(for: display, options: options))
        self.options = options
    }

    @MainActor
    private func startNow(_ options: Options) async throws {
        await stopNow()
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw CaptureError.permissionDenied
        }
        guard let display = content.displays.first(where: { $0.displayID == options.displayID }) else {
            throw CaptureError.displayNotFound
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let stream = SCStream(filter: filter, configuration: configuration(for: display, options: options),
                              delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        state.withLockUnchecked {
            $0 = State(frame: $0.frame, pointSize: SIMD2(Double(display.width), Double(display.height)),
                       displayID: display.displayID,
                       source: ObjectIdentifier(stream))
        }
        startingStream = stream
        startingStreamDied = false
        defer { startingStream = nil }
        do {
            try await stream.startCapture()
            if startingStreamDied { throw CaptureError.stoppedWhileStarting }
        } catch {
            state.withLockUnchecked { $0.source = nil }
            throw error
        }
        self.stream = stream
        self.display = display
        self.options = options
    }

    @MainActor
    private func stopNow() async {
        guard let stream else { return }
        forgetStream()
        state.withLockUnchecked { $0 = State() }
        try? await stream.stopCapture()
    }

    @MainActor
    private func forgetStream() {
        stream = nil
        display = nil
        options = nil
    }

    private func configuration(for display: SCDisplay, options: Options) -> SCStreamConfiguration {
        let scale = options.nativeScale ? Self.backingScale(of: options.displayID) : 1
        let configuration = SCStreamConfiguration()
        configuration.width = Int((Double(display.width) * scale).rounded())
        configuration.height = Int((Double(display.height) * scale).rounded())
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.showsCursor = options.showCursor
        configuration.queueDepth = 4
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(options.framesPerSecond, 30)))
        configuration.capturesAudio = false
        return configuration
    }

    static func backingScale(of displayID: CGDirectDisplayID) -> Double {
        guard let mode = CGDisplayCopyDisplayMode(displayID), mode.width > 0 else { return 1 }
        return Double(mode.pixelWidth) / Double(mode.width)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid, Self.carriesNewPixels(sampleBuffer),
              let frame = SurfaceFrame(sampleBuffer, device: device) else { return }
        let source = ObjectIdentifier(stream)
        state.withLockUnchecked {
            guard $0.source == source else { return }
            $0.frame = frame
            $0.frameCount += 1
            $0.lastFrameTime = CACurrentMediaTime()
        }
    }

    private static func carriesNewPixels(_ sampleBuffer: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
            as? [[SCStreamFrameInfo: Any]],
            let raw = attachments.first?[.status] as? Int else { return false }
        return SCFrameStatus(rawValue: raw) == .complete
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            if self.startingStream === stream { self.startingStreamDied = true }
            guard self.stream === stream else { return }
            self.forgetStream()
            self.onStop?()
        }
    }
}
