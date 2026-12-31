import CoreMedia
import Foundation
import Metal
import os
import ScreenCaptureKit

/// One captured desktop frame. Holding the sample buffer keeps its surface
/// out of the capture pool while the frame is on screen.
final class CapturedFrame {
    let texture: MTLTexture
    private let buffer: CMSampleBuffer

    init(texture: MTLTexture, buffer: CMSampleBuffer) {
        self.texture = texture
        self.buffer = buffer
    }
}

enum CaptureError: LocalizedError {
    case displayNotFound
    case permissionDenied

    var errorDescription: String? {
        switch self {
        case .displayNotFound: "The display to capture is not available."
        case .permissionDenied:
            "Screen Recording permission is needed. Allow LumaAnchor in System Settings → Privacy & Security → Screen & System Audio Recording, then press Start again."
        }
    }
}

/// Captures one display with ScreenCaptureKit and hands frames over as Metal
/// textures backed by the capture surfaces, without copying pixels.
final class ScreenCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    struct Options: Equatable {
        var displayID: CGDirectDisplayID
        /// Capture at native pixels instead of one texel per point.
        var nativeScale: Bool
        var showCursor: Bool
        var framesPerSecond: Int
    }

    private struct State {
        var frame: CapturedFrame?
        var frameCount = 0
    }

    private let device: MTLDevice
    private let queue = DispatchQueue(label: "lumaanchor.capture", qos: .userInteractive)
    private let state = OSAllocatedUnfairLock(initialState: State())
    private var stream: SCStream?
    private var display: SCDisplay?
    private(set) var options: Options?
    /// Size of the captured display in points.
    private(set) var pointSize = SIMD2<Double>(1, 1)
    var onStop: ((Error?) -> Void)?

    init(device: MTLDevice) {
        self.device = device
    }

    var isRunning: Bool { stream != nil }

    /// Newest frame; the render loop calls this once per display refresh.
    var latestFrame: CapturedFrame? { state.withLock { $0.frame } }

    /// Frames delivered since the last call, for the capture-rate readout.
    func takeFrameCount() -> Int {
        state.withLock { current in
            defer { current.frameCount = 0 }
            return current.frameCount
        }
    }

    /// Starts capturing, or retunes the running stream when only the scale or cursor changed.
    func apply(_ options: Options) async throws {
        guard let stream, let display, self.options?.displayID == options.displayID else {
            try await start(options)
            return
        }
        try await stream.updateConfiguration(configuration(for: display, options: options))
        self.options = options
    }

    private func start(_ options: Options) async throws {
        await stop()
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw CaptureError.permissionDenied
        }
        guard let display = content.displays.first(where: { $0.displayID == options.displayID }) else {
            throw CaptureError.displayNotFound
        }
        // The app's own control windows stay in the picture; the output window lives on the glasses display.
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let stream = SCStream(filter: filter, configuration: configuration(for: display, options: options),
                              delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
        self.display = display
        self.options = options
        pointSize = SIMD2(Double(display.width), Double(display.height))
    }

    func stop() async {
        guard let stream else { return }
        self.stream = nil
        options = nil
        try? await stream.stopCapture()
        state.withLock { $0 = State() }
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
        guard type == .screen, sampleBuffer.isValid, Self.isComplete(sampleBuffer),
              let pixelBuffer = sampleBuffer.imageBuffer,
              let surface = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue() else { return }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.pixelFormat, width: CVPixelBufferGetWidth(pixelBuffer),
            height: CVPixelBufferGetHeight(pixelBuffer), mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor, iosurface: surface, plane: 0) else { return }
        let frame = CapturedFrame(texture: texture, buffer: sampleBuffer)
        state.withLock {
            $0.frame = frame
            $0.frameCount += 1
        }
    }

    /// Idle frames carry no new pixels; only complete ones replace the picture.
    private static func isComplete(_ sampleBuffer: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
            as? [[SCStreamFrameInfo: Any]],
            let raw = attachments.first?[.status] as? Int else { return false }
        return SCFrameStatus(rawValue: raw) == .complete
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        self.stream = nil
        options = nil
        onStop?(error)
    }
}
