import SwiftUI

/// Titled group of rows in the control panel, separated from its neighbours by space alone.
struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .kerning(0.4)
                .foregroundStyle(.secondary)
            content
        }
    }
}

/// Switch with a title on the left and a plain explanation below.
struct ToggleRow: View {
    let title: String
    let caption: String
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: $isOn) {
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            Text(caption)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, 56)
        }
    }
}

/// Title above a full-width control.
struct StackedRow<Content: View>: View {
    let title: String
    var value: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                if let value {
                    Text(value).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            content
        }
    }
}
