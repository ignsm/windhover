import SwiftUI

struct PictureSections: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Picker("Text", selection: $model.settings.projection) {
                Text(ProjectionMode.flatPan.title).tag(ProjectionMode.flatPan)
                Text(ProjectionMode.perspective.title).tag(ProjectionMode.perspective)
            }
            .pickerStyle(.segmented)
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("Sharpness", value: "\(Int((model.settings.sharpness * 100).rounded()))%")
                Slider(value: $model.settings.sharpness, in: 0...1)
            }
            Toggle("Show the pointer", isOn: $model.settings.showCursor)
        } header: {
            Text("Picture")
        } footer: {
            Text((model.settings.projection == .flatPan
                ? "The screen always faces you; at rest every pixel is copied exactly. "
                : "The screen behaves like a real flat monitor, slightly softer away from its centre. ")
                + "Below 100% size the picture is always sharpened to at least "
                + "\(Int(Settings.sharpnessWhenShrunk * 100))%.")
        }
    }
}
