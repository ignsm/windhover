import SwiftUI

struct ScreensSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            MainScreenChoice(selection: $model.settings.mainScreen)
            Picker("How many", selection: $model.settings.screenCount) {
                ForEach(1...Settings.maximumScreenCount, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.segmented)
            if model.settings.screenCount > 1 {
                ScreenArrangement(mainIndex: $model.settings.mainScreenIndex, count: model.settings.screenCount)
            }
        } header: {
            Text("Screens")
        } footer: {
            Text(note)
        }
    }

    private var note: String {
        let main = model.settings.isSeparate
            ? "macOS sees a second display above the Mac's own: move the pointer up to reach it. "
                + "Its pixels match the glasses one to one, so text is not rescaled. "
            : ""
        let extras = model.settings.screenCount > 1
            ? "Drag the main screen to where it should stand. Recenter puts it in front of you. "
            : "Extra screens stand beside the main one in an arc. "
        return main + extras + "macOS treats the added screens as real displays: drag windows onto them. "
            + "They go away on Stop."
    }
}

struct SeparateSizeRow: View {
    @Bindable var model: AppModel

    var body: some View {
        Picker("Screen size", selection: $model.settings.separateShare) {
            ForEach(SeparateScreen.shares, id: \.self) { share in
                Text(label(share)).tag(share)
            }
        }
        .disabled(model.settings.magnifierOn)
    }

    private func label(_ share: Double) -> String {
        let size = SeparateScreen.size(share: share)
        return "\(Int((share * 100).rounded()))% · \(Int(size.width)) × \(Int(size.height))"
    }
}
