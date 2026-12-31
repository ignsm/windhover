import Foundation
import os
import simd

struct TrackerSample {
    var pose: Pose
    var isStable: Bool
}

struct TrackerInfo: Equatable {
    var sdkVersion = ""
    var firmware = ""
    var is6DoF = false
}

enum TrackerError: LocalizedError {
    case unsupportedProduct(Int)
    case openFailed(code: Int32)

    var errorDescription: String? {
        switch self {
        case .unsupportedProduct(let id):
            String(format: "The SDK does not support product 0x%04X.", id)
        case .openFailed(let code):
            switch code {
            case -2: "The glasses are busy or not reachable over USB. Quit SpaceWalker and try again."
            case -7: "The glasses firmware rejected the tracking request (SDK code -7)."
            case -8: "The glasses calibration could not be read (SDK code -8)."
            default: "The VITURE SDK could not open the glasses (code \(code))."
            }
        }
    }
}

final class HeadTracker: @unchecked Sendable {
    private let handle = OSAllocatedUnfairLock<UnsafeMutableRawPointer?>(uncheckedState: nil)
    private let details = OSAllocatedUnfairLock(initialState: TrackerInfo())

    var info: TrackerInfo { details.withLock { $0 } }

    var isOpen: Bool { handle.withLockUnchecked { $0 != nil } }

    static var sdkVersion: String { String(cString: la_sdk_version()) }

    func open(productID: Int, sixDoF: Bool) throws {
        close()
        guard la_product_supported(Int32(productID)) == 1 else { throw TrackerError.unsupportedProduct(productID) }
        let cache = Self.cacheDirectory()
        var code: Int32 = 0
        var firmware = [CChar](repeating: 0, count: 128)
        let opened = la_open(Int32(productID), sixDoF ? 1 : 0, cache, &code, &firmware, Int32(firmware.count))
        guard let opened else { throw TrackerError.openFailed(code: code) }
        let opening = TrackerInfo(sdkVersion: Self.sdkVersion, firmware: String(cString: firmware), is6DoF: sixDoF)
        details.withLock { $0 = opening }
        handle.withLockUnchecked { $0 = opened }
    }

    func close() {
        let previous = handle.withLockUnchecked { current -> UnsafeMutableRawPointer? in
            defer { current = nil }
            return current
        }
        la_close(previous)
    }

    func sample(prediction: Double) -> TrackerSample? {
        handle.withLockUnchecked { pointer -> TrackerSample? in
            guard let pointer else { return nil }
            var raw = LAPose()
            guard la_pose(pointer, prediction, &raw) == 0 else { return nil }
            let vector = simd_double4(Double(raw.qx), Double(raw.qy), Double(raw.qz), Double(raw.qw))
            let length = simd_length(vector)
            guard length > 0.5, length.isFinite else { return nil }
            let position = SIMD3(Double(raw.px), Double(raw.py), Double(raw.pz))
            return TrackerSample(pose: Pose(orientation: simd_quatd(vector: vector / length), position: position),
                                 isStable: raw.status == 0)
        }
    }

    func imuState() -> LAImuState {
        var state = LAImuState()
        la_imu_state(&state)
        return state
    }

    func gyroHistory(count: Int) -> [Float] {
        var buffer = [Float](repeating: 0, count: count)
        let filled = la_gyro_history(&buffer, Int32(count))
        return Array(buffer.prefix(Int(filled)))
    }

    private static func cacheDirectory() -> String {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = base.appendingPathComponent("LumaAnchor/sdk", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.path
    }
}
