import AVFoundation
import CoreVideo

final class MovieFile {
    static let framesPerSecond = 60.0

    let url: URL
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private var lastTime = CMTime.invalid
    private var isClosed = false

    init(url: URL, width: Int, height: Int) throws {
        self.url = url
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.movieFragmentInterval = CMTime(seconds: 5, preferredTimescale: 600)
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

    var failure: Error? { writer.status == .failed ? writer.error ?? CaptureFileError.cannotWrite(url) : nil }

    func append(_ buffer: CVPixelBuffer, at seconds: CFTimeInterval) {
        let time = CMTime(seconds: seconds, preferredTimescale: 1_000_000)
        guard !isClosed, writer.status == .writing else { return }
        if !lastTime.isValid {
            writer.startSession(atSourceTime: time)
        } else if time <= lastTime {
            return
        }
        if input.isReadyForMoreMediaData, adaptor.append(buffer, withPresentationTime: time) {
            lastTime = time
        } else if !lastTime.isValid {
            lastTime = time
        }
    }

    func close(then report: @escaping (Error?) -> Void) {
        guard !isClosed else { return }
        isClosed = true
        guard writer.status == .writing, lastTime.isValid else {
            let reason = failure ?? CaptureFileError.nothingRecorded
            writer.cancelWriting()
            return report(reason)
        }
        input.markAsFinished()
        writer.finishWriting { [self] in
            report(writer.status == .completed ? nil : writer.error ?? CaptureFileError.cannotWrite(url))
        }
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
