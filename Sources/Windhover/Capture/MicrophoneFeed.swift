import AVFoundation

final class MicrophoneFeed: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    let channels: Int
    var onSamples: ((CMSampleBuffer) -> Void)?
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "windhover.capture-microphone", qos: .userInitiated)

    init?(device chosen: AVCaptureDevice? = nil) {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              let device = chosen ?? AVCaptureDevice.default(for: .audio),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return nil }
        let output = AVCaptureAudioDataOutput()
        guard session.canAddOutput(output) else { return nil }
        let format = device.activeFormat.formatDescription.audioStreamBasicDescription
        channels = min(2, max(1, Int(format?.mChannelsPerFrame ?? 1)))
        super.init()
        session.addInput(input)
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
    }

    func start() {
        queue.async { [session] in session.startRunning() }
    }

    func stop() {
        queue.async { [session] in session.stopRunning() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        onSamples?(sampleBuffer)
    }
}
