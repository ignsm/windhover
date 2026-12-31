import SwiftUI

struct RoomPane: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Toggle(isOn: $model.settings.showSurroundings) {
                Text("Show the room when I turn away")
                Text("Uses the camera in the glasses. The view is a little late and not to scale.")
            }
            if let problem = model.cameraProblem {
                Text(problem).foregroundStyle(.red)
            }
        } footer: {
            if !model.settings.fixedInRoom {
                Text("Works when the screen is fixed in the room. Now it follows your head, so the room is not shown.")
            }
        }
        if model.settings.showSurroundings {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("The room appears", value: threshold)
                    Slider(value: $model.settings.roomAfterHiddenShare, in: range) {
                        EmptyView()
                    } minimumValueLabel: {
                        Text("Sooner").font(.callout).foregroundStyle(.secondary)
                    } maximumValueLabel: {
                        Text("Later").font(.callout).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                if model.settings.keepInView {
                    Text("With Come along the screen never leaves the view by more than "
                        + "\(Int(((1 - SceneGeometry.leashVisibleShare) * 100).rounded()))%, so Later stops earlier.")
                }
            }
            .disabled(!model.settings.fixedInRoom)
        }
    }

    private var range: ClosedRange<Double> {
        let range = Settings.roomAfterRange
        return range.lowerBound...(model.settings.keepInView ? SceneGeometry.latestRoomThresholdOnLeash
            : range.upperBound)
    }

    private var threshold: String {
        "when \(Int((model.settings.roomThreshold * 100).rounded()))% of the screen is out of view"
    }
}
