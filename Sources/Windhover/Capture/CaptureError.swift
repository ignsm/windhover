import Foundation

enum CaptureError: LocalizedError {
    case displayNotFound
    case permissionDenied
    case stoppedWhileStarting

    var errorDescription: String? {
        switch self {
        case .displayNotFound: "The display to capture is not available."
        case .stoppedWhileStarting: "macOS stopped the screen capture as it started."
        case .permissionDenied:
            "Screen Recording permission is needed. Allow Windhover in System Settings → Privacy & Security → "
                + "Screen & System Audio Recording, then relaunch Windhover."
        }
    }
}
