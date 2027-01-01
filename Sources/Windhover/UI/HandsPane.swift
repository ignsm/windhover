import SwiftUI

struct HandsPane: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Toggle(isOn: $model.settings.showHands) {
                Text("Show my hands over the screen")
                Text("They are cut out of the camera picture and drawn on top of the screen.")
            }
            Toggle(isOn: $model.settings.handGestures) {
                Text("Control with hand gestures")
                Text("Touch thumb and index finger together to pinch.")
            }
            if model.settings.usesHands {
                LabeledContent("The camera sees", value: seen)
            }
            if let problem = model.cameraProblem {
                Text(problem).foregroundStyle(.red)
            }
        } footer: {
            Text("Uses the camera in the glasses. Raise a hand in front of them so the camera can see it.")
        }
        if model.settings.handGestures {
            Section("Gestures") {
                GestureRow(symbol: "hand.point.up.left", title: "Click",
                           how: "Pinch on the thing you see under your fingers and let go. Twice for a double click")
                GestureRow(symbol: "arrow.up.and.down", title: "Scroll",
                           how: "Pinch and move straight away. The page follows the hand in any direction")
                GestureRow(symbol: "hand.draw", title: "Drag",
                           how: "Pinch, hold still until the mark turns blue, then move")
                GestureRow(symbol: "arrow.up.left.and.arrow.down.right", title: "Screen size",
                           how: "Pinch with both hands and pull them apart or together")
                GestureRow(symbol: "rotate.right", title: "Tilt",
                           how: "Pinch with both hands, then raise one and lower the other. Level hands set it back to zero")
                GestureRow(symbol: "hand.wave", title: "Next screen or space",
                           how: "Wave a hand left or right. With one screen it switches the space or full-screen app on the Mac")
            }
        }
    }

    private var seen: String {
        guard model.isShowing else { return "Nothing until the picture is showing" }
        switch model.handsInView {
        case nil: return "No picture yet"
        case 0: return "No hands"
        case 1: return "One hand"
        default: return "Two hands"
        }
    }
}

private struct GestureRow: View {
    let symbol: String
    let title: String
    let how: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(how).font(.callout).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 24)
        }
        .padding(.vertical, 2)
    }
}
