import AVFoundation
import Metal
import os

/// Live picture from the colour camera built into the glasses, as Metal textures.
/// The glasses expose it to macOS as an ordinary USB camera.
final class GlassesCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct Frame {
        let texture: MTLTexture
        /// Keeps the surface behind the texture alive while it is drawn.
        let buffer: CMSampleBuffer
    }

    enum CameraError: LocalizedError {
        case notFound, cannotOpen(String)

        var errorDescription: String? {
            switch self {
            case .notFound: "The camera of the glasses was not found."
            case .cannotOpen(let reason): "The camera of the glasses could not be opened: \(reason)"
            }
        }
    }

    private let device: MTLDevice
    private let queue = DispatchQueue(label: "lumaanchor.camera")
    private let latest = OSAllocatedUnfairLock<Frame?>(initialState: nil)
    private var session: AVCaptureSession?

    init(device: MTLDevice) {
        self.device = device
    }

    var latestFrame: Frame? { latest.withLock { $0 } }
    var isRunning: Bool { session != nil }

    func start(glassesProductID: Int) throws {
        guard session == nil else { return }
        guard let camera = Self.find(glassesProductID: glassesProductID) else { throw CameraError.notFound }
        let session = AVCaptureSession()
        do {
            let input = try AVCaptureDeviceInput(device: camera)
            guard session.canAddInput(input) else { throw CameraError.cannotOpen("the input was refused") }
            session.addInput(input)
        } catch let error as CameraError {
            throw error
        } catch {
            throw CameraError.cannotOpen(error.localizedDescription)
        }
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { throw CameraError.cannotOpen("the output was refused") }
        session.addOutput(output)
        self.session = session
        queue.async { session.startRunning() }
    }

    func stop() {
        guard let session else { return }
        self.session = nil
        queue.async { session.stopRunning() }
        latest.withLock { $0 = nil }
    }

    /// The external camera whose USB ids are the ones the SDK names for these glasses.
    private static func find(glassesProductID: Int) -> AVCaptureDevice? {
        var vendor: Int32 = 0
        var product: Int32 = 0
        guard la_camera_ids(Int32(glassesProductID), &vendor, &product) == 0 else { return nil }
        let wanted = "VendorID_\(vendor) ProductID_\(product)"
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .video,
                                                         position: .unspecified)
        return discovery.devices.first { $0.modelID.contains(wanted) }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixelBuffer = sampleBuffer.imageBuffer,
              let surface = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue() else { return }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.pixelFormat, width: CVPixelBufferGetWidth(pixelBuffer),
            height: CVPixelBufferGetHeight(pixelBuffer), mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor, iosurface: surface, plane: 0) else { return }
        let frame = Frame(texture: texture, buffer: sampleBuffer)
        latest.withLock { $0 = frame }
    }
}
