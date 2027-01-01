import SwiftUI

struct MainScreenChoice: View {
    @Binding var selection: MainScreenSource

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            option(.macCopy, title: "Copy of the Mac screen", note: "The glasses show what the Mac display shows.")
            option(.separate, title: "Separate screen", note: "A second display above the Mac's own. Sharpest text.")
        }
        .padding(.vertical, 6)
    }

    private func option(_ source: MainScreenSource, title: String, note: String) -> some View {
        let isChosen = selection == source
        return Button { selection = source } label: {
            VStack(spacing: 10) {
                drawing(of: source)
                VStack(spacing: 3) {
                    Text(title).font(.callout.weight(.semibold))
                    Text(note).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(isChosen ? 0.1 : 0)))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isChosen ? Color.accentColor : Color.primary.opacity(0.14), lineWidth: isChosen ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title). \(note)")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func drawing(of source: MainScreenSource) -> some View {
        VStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 5).fill(Color.accentColor).frame(width: 72, height: 44)
            Image(systemName: source == .macCopy ? "equal" : "arrow.up")
                .font(.caption.weight(.bold)).foregroundStyle(.secondary)
            RoundedRectangle(cornerRadius: 4)
                .fill(source == .macCopy ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.18))
                .frame(width: 50, height: 30)
        }
        .accessibilityHidden(true)
    }
}
