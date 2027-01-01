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
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        output.setSampleBufferDelegate(self, queue: queue)
    }

    func start() {
        queue.async { [session] in session.startRunning() }
    }

    func stop() {
        queue.async { [session] in session.stopRunning() }
    }

    private func onHostClock(_ samples: CMSampleBuffer) -> CMSampleBuffer {
        guard let clock = session.synchronizationClock, clock != CMClockGetHostTimeClock() else { return samples }
        var timing = CMSampleTimingInfo(
            duration: samples.duration,
            presentationTimeStamp: CMSyncConvertTime(samples.presentationTimeStamp, from: clock,
                                                     to: CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid)
        var retimed: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: samples, sampleTimingEntryCount: 1,
                                              sampleTimingArray: &timing, sampleBufferOut: &retimed)
        return retimed ?? samples
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        onSamples?(onHostClock(sampleBuffer))
    }
}
