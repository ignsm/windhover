import SwiftUI

enum Pane: String, CaseIterable, Identifiable {
    case screen, picture, steadiness, room, hands, general, shortcuts, voice, expert, diagnostics

    var id: Self { self }
    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .screen: "display"
        case .picture: "textformat.size"
        case .steadiness: "scope"
        case .room: "camera"
        case .hands: "hand.raised"
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .voice: "mic"
        case .expert: "wrench.and.screwdriver"
        case .diagnostics: "waveform.path.ecg"
        }
    }

    var needsGlasses: Bool { [.screen, .picture, .steadiness, .room, .hands].contains(self) }
}

extension AppModel {
    var startTitle: String {
        switch phase {
        case .idle: "Start"
        case .starting: "Starting…"
        case .showing: "Stop"
        case .waitingForGlasses: "Stop waiting"
        }
    }

    var statusTitle: String {
        switch phase {
        case .idle: glassesConnected ? "Luma Ultra connected" : "Glasses not connected"
        case .starting: "Starting…"
        case .showing: "Showing on Luma Ultra"
        case .waitingForGlasses: "Glasses unplugged"
        }
    }

    var statusText: String {
        switch phase {
        case .idle: return glassesConnected ? "Ready to show the desktop" : "Plug the glasses into USB-C"
        case .starting: return "Setting up the displays"
        case .waitingForGlasses: return "The picture comes back when they return"
        case .showing:
            if isRecording { return "Recording video" }
            if settings.trackingMode == .sixDoF, !diagnostics.trackerStable { return "Still learning the room" }
            return String(format: "%.0f fps", diagnostics.framesPerSecond)
        }
    }

    var canStart: Bool { phase != .idle || glassesConnected }
    var canRecentre: Bool { isShowing && settings.trackingMode != .off }
}

struct StatusLine: View {
    let model: AppModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(model.isShowing ? Color.green : (model.glassesConnected ? Color.accentColor : Color.secondary))
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.statusTitle).font(.callout.weight(.medium))
                Text(model.statusText).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}
