import SwiftUI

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
