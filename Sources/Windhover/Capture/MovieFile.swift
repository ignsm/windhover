import AVFoundation
import CoreVideo

final class MovieFile {
    static let framesPerSecond = 60.0

    let url: URL
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private var lastTime = CMTime.invalid

    init(url: URL, width: Int, height: Int) throws {
        self.url = url
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: width * height * 10,
                AVVideoExpectedSourceFrameRateKey: Self.framesPerSecond,
            ],
        ]
        input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        guard writer.canAdd(input) else { throw CaptureFileError.cannotWrite(url) }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CaptureFileError.cannotWrite(url) }
    }

    func append(_ buffer: CVPixelBuffer, at seconds: CFTimeInterval) {
        let time = CMTime(seconds: seconds, preferredTimescale: 1_000_000)
        guard writer.status == .writing else { return }
        if !lastTime.isValid { writer.startSession(atSourceTime: time) }
        guard !lastTime.isValid || time > lastTime, input.isReadyForMoreMediaData else { return }
        if adaptor.append(buffer, withPresentationTime: time) { lastTime = time }
    }

    func finish() async throws {
        guard lastTime.isValid else {
            writer.cancelWriting()
            throw CaptureFileError.nothingRecorded
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CaptureFileError.cannotWrite(url) }
    }
}

enum CaptureFileError: LocalizedError {
    case cannotWrite(URL), nothingRecorded

    var errorDescription: String? {
        switch self {
        case .cannotWrite(let url): "Could not save to \(url.deletingLastPathComponent().lastPathComponent)"
        case .nothingRecorded: "Nothing was recorded"
        }
    }
}
