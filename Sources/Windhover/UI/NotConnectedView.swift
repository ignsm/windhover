import SwiftUI

struct NotConnectedView: View {
    var problem: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 28) {
            beacon
            VStack(spacing: 8) {
                Text("Plug in your glasses").font(.title2.weight(.semibold))
                Text("Windhover notices them by itself and gets ready to show your desktop.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 16) {
                step(symbol: "cable.connector", text: "Connect VITURE Luma Ultra to a USB-C port on this Mac.")
                step(symbol: "xmark.circle",
                     text: "Quit SpaceWalker if it is open. Only one app can use the glasses at a time.")
            }
            if let problem {
                Text(problem)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var beacon: some View {
        ZStack {
            if !reduceMotion {
                TimelineView(.animation) { timeline in
                    let seconds = timeline.date.timeIntervalSinceReferenceDate
                    ZStack {
                        ForEach(0..<2, id: \.self) { ring in
                            let progress = (seconds / 2.4 + Double(ring) / 2).truncatingRemainder(dividingBy: 1)
                            let eased = 1 - (1 - progress) * (1 - progress)
                            Circle()
                                .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1.5)
                                .frame(width: 116, height: 116)
                                .scaleEffect(1 + 0.55 * eased)
                                .opacity(1 - eased)
                        }
                    }
                }
            }
            Circle()
                .fill(Color.accentColor.opacity(0.12))
                .frame(width: 116, height: 116)
            Image(systemName: "eyeglasses")
                .font(.system(size: 50, weight: .light))
                .foregroundStyle(Color.accentColor)
        }
        .frame(width: 180, height: 160)
        .accessibilityHidden(true)
    }

    private func step(symbol: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
