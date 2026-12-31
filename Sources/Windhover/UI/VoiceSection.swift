import SwiftUI

struct VoiceSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            Toggle("Listen for voice commands", isOn: $model.settings.voiceEnabled)
            Picker("Listen", selection: $model.settings.voiceHoldToTalk) {
                Text("All the time, after the wake word").tag(false)
                Text("Only while I hold \(model.settings.shortcutLabel(for: .talk))").tag(true)
            }
            Picker("Language", selection: $model.settings.voiceLanguage) {
                ForEach(VoiceLanguage.allCases) { Text($0.title).tag($0) }
            }
            TextField("Wake word", text: $model.settings.voiceWakeWord,
                      prompt: Text(model.settings.voiceLanguage.defaultWakeWord))
                .disabled(model.settings.voiceHoldToTalk)
            if let problem = model.voiceProblem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            if model.settings.voiceEnabled {
                LabeledContent("Heard just now") {
                    Text(model.voiceHeard.isEmpty ? "Nothing yet" : model.voiceHeard).foregroundStyle(.secondary)
                }
            }
            ForEach(model.settings.voiceLanguage.examples(wakeWord: model.settings.voiceWakeWord), id: \.command) { example in
                LabeledContent(example.command.title) {
                    Text("“\(example.phrase)”").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Voice commands")
        } footer: {
            Text("Speech is recognised on this Mac and is not sent anywhere. Say the wake word first, then the "
                + "command, in the language chosen above. Pick a wake word the recogniser hears reliably: a short "
                + "common word works best. While the shortcut is held the wake word is not needed.")
        }
    }
}
