import SwiftUI

/// Full-width choice between a few options, drawn as one bar with the chosen option raised.
struct ChoiceBar<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isChosen = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .fontWeight(isChosen ? .semibold : .regular)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background {
                    if isChosen {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .shadow(color: .black.opacity(0.18), radius: 1, y: 1)
                    }
                }
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 38)
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
    }
}

/// Large button of the control window: filled for the main action, outlined otherwise.
struct PanelButtonStyle: ButtonStyle {
    var fill: Color?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(fill == nil ? .regular : .semibold)
            .foregroundStyle(fill == nil ? Color.primary : Color.white)
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background {
                RoundedRectangle(cornerRadius: 9)
                    .fill(fill ?? Color(nsColor: .controlBackgroundColor))
                    .overlay {
                        if fill == nil {
                            RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.18))
                        }
                    }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 9))
    }
}
