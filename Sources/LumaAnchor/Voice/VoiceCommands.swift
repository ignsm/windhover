import AVFoundation
import Speech

/// Listens for spoken commands. Recognition runs on this Mac only: requests
/// are marked on-device, and listening does not start if that is unavailable.
final class VoiceCommands {
    enum Problem: LocalizedError {
        case microphoneDenied, speechDenied, onDeviceUnavailable(VoiceLanguage), audio(String)

        var errorDescription: String? {
            switch self {
            case .microphoneDenied:
                "Microphone access is off. Allow LumaAnchor in System Settings → Privacy & Security → Microphone."
            case .speechDenied:
                "Speech recognition is off. Allow LumaAnchor in System Settings → Privacy & Security → Speech Recognition."
            case .onDeviceUnavailable(let language):
                "On-device recognition for \(language.title) is not installed. Turn on Dictation for this language in System Settings → Keyboard."
            case .audio(let reason): "The microphone could not be started: \(reason)"
            }
        }
    }

    /// Both are called on the main thread.
    var onCommand: ((VoiceCommand) -> Void)?
    var onProblem: ((Problem?) -> Void)?
    /// The latest words the recogniser made out, for checking that it hears at all.
    var onHeard: ((String) -> Void)?

    private let engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var parser = VoiceCommandParser(language: .english)
    private var generation = 0
    private var needsWakeWord = true
    private var lastCommand: (command: VoiceCommand, time: Date)?
    private(set) var isListening = false

    func start(language: VoiceLanguage, needsWakeWord: Bool = true) {
        stop()
        self.needsWakeWord = needsWakeWord
        generation += 1
        let current = generation
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            guard granted else { return self.report(.microphoneDenied, generation: current) }
            SFSpeechRecognizer.requestAuthorization { status in
                DispatchQueue.main.async {
                    guard current == self.generation else { return }
                    guard status == .authorized else { return self.report(.speechDenied, generation: current) }
                    self.begin(language: language)
                }
            }
        }
    }

    func stop() {
        generation += 1
        isListening = false
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
    }

    private func begin(language: VoiceLanguage) {
        guard let recognizer = SFSpeechRecognizer(locale: language.locale), recognizer.supportsOnDeviceRecognition else {
            return report(.onDeviceUnavailable(language), generation: generation)
        }
        self.recognizer = recognizer
        parser = VoiceCommandParser(language: language, needsWakeWord: needsWakeWord)
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { return report(.audio("no input device"), generation: generation) }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.request?.append(buffer)
        }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            return report(.audio(error.localizedDescription), generation: generation)
        }
        isListening = true
        onProblem?(nil)
        startTask()
    }

    /// One recognition task covers one stretch of speech; a new one follows it.
    private func startTask() {
        guard isListening, let recognizer else { return }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        request.contextualStrings = parser.language.wakeWords + parser.language.phrases.flatMap(\.words)
        self.request = request
        parser.reset()
        let current = generation
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, current == self.generation else { return }
                if let result {
                    self.onHeard?(result.bestTranscription.formattedString)
                    let commands = self.parser.consume(result.bestTranscription.formattedString)
                    for command in commands where self.isNew(command) { self.onCommand?(command) }
                    if !commands.isEmpty, !result.isFinal {
                        // Close this stretch of speech so the next command starts from a clean transcript.
                        self.request?.endAudio()
                        self.request = nil
                    }
                }
                if error != nil || result?.isFinal == true {
                    self.task = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        if current == self.generation { self.startTask() }
                    }
                }
            }
        }
    }

    /// A revised transcript can repeat a command that was just carried out; such repeats are dropped.
    private func isNew(_ command: VoiceCommand) -> Bool {
        let now = Date()
        defer { lastCommand = (command, now) }
        guard let last = lastCommand else { return true }
        return last.command != command || now.timeIntervalSince(last.time) > 1.5
    }

    private func report(_ problem: Problem, generation current: Int) {
        DispatchQueue.main.async {
            guard current == self.generation else { return }
            self.onProblem?(problem)
        }
    }
}
