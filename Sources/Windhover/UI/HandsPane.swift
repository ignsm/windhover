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
                GestureMap()
                GestureRow(symbol: "sun.max", title: "Brightness",
                           how: "Pinch near the left edge and move up or down")
                GestureRow(symbol: "speaker.wave.2", title: "Volume",
                           how: "Pinch near the right edge and move up or down")
                GestureRow(symbol: "arrow.up.and.down", title: "Scroll",
                           how: "Pinch in the middle and drag up or down. The page under the pointer follows the hand")
                GestureRow(symbol: "plus.magnifyingglass", title: "Page zoom",
                           how: "Pinch in the middle and drag right to zoom in, left to zoom out")
                GestureRow(symbol: "arrow.up.left.and.arrow.down.right", title: "Screen size",
                           how: "Pinch with both hands and pull them apart or together")
                GestureRow(symbol: "rotate.right", title: "Tilt",
                           how: "Pinch with both hands, then raise one and lower the other. The tilt is kept as the Tilt setting; level hands set it back to zero")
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

private struct GestureMap: View {
    var body: some View {
        GeometryReader { area in
            let edge = area.size.width * HandGestures.edgeShare
            HStack(spacing: 0) {
                zone("sun.max", "Brightness").frame(width: edge).background(.quaternary)
                zone("arrow.up.and.down", "Scroll").frame(maxWidth: .infinity)
                zone("speaker.wave.2", "Volume").frame(width: edge).background(.quaternary)
            }
        }
        .frame(height: 132)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.separator))
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func zone(_ symbol: String, _ title: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.title2)
            Text(title).font(.callout)
        }
        .foregroundStyle(.secondary)
        .frame(maxHeight: .infinity)
    }
}
