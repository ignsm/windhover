import AVFoundation
import os
import Speech

final class VoiceCommands {
    enum Problem: LocalizedError {
        case microphoneDenied, speechDenied, onDeviceUnavailable(VoiceLanguage), audio(String)

        var errorDescription: String? {
            switch self {
            case .microphoneDenied:
                "Microphone access is off. Allow Windhover in System Settings → Privacy & Security → Microphone."
            case .speechDenied:
                "Speech recognition is off. Allow Windhover in System Settings → Privacy & Security → "
                    + "Speech Recognition."
            case .onDeviceUnavailable(let language):
                "On-device recognition for \(language.title) is not installed. Turn on Dictation for this "
                    + "language in System Settings → Keyboard."
            case .audio(let reason): "The microphone could not be started: \(reason)"
            }
        }
    }

    var onCommand: ((AppCommand) -> Void)?
    var onProblem: ((Problem?) -> Void)?
    var onHeard: ((String) -> Void)?

    private let engine = AVAudioEngine()
    private let request = OSAllocatedUnfairLock<SFSpeechAudioBufferRecognitionRequest?>(uncheckedState: nil)
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var parser = VoiceCommandParser(language: .english)
    private var generation = 0
    private var hasTap = false
    private var isWanted = false
    private var lastCommand: (command: AppCommand, time: Date)?
    private var settle: DispatchWorkItem?
    private var held: String?
    private var engineObserver: NSObjectProtocol?
    private(set) var isListening = false

    init() {
        engineObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in self?.restartAfterDeviceChange() }
    }

    deinit {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
    }

    func start(language: VoiceLanguage, wakeWord: String, needsWakeWord: Bool = true) {
        stop()
        isWanted = true
        parser = VoiceCommandParser(language: language, wakeWord: wakeWord, needsWakeWord: needsWakeWord)
        let current = generation
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            guard granted else { return self.report(.microphoneDenied, generation: current) }
            SFSpeechRecognizer.requestAuthorization { status in
                DispatchQueue.main.async {
                    guard current == self.generation else { return }
                    guard status == .authorized else { return self.report(.speechDenied, generation: current) }
                    self.begin()
                }
            }
        }
    }

    func stop() {
        actOnHeldWords()
        generation += 1
        isWanted = false
        isListening = false
        task?.cancel()
        task = nil
        endRequest()
        removeTap()
        engine.stop()
    }

    private func restartAfterDeviceChange() {
        guard isWanted, !engine.isRunning else { return }
        start(language: parser.language, wakeWord: parser.wakeWord, needsWakeWord: parser.needsWakeWord)
    }

    private func begin() {
        let language = parser.language
        guard let recognizer = SFSpeechRecognizer(locale: language.locale), recognizer.supportsOnDeviceRecognition else {
            return report(.onDeviceUnavailable(language), generation: generation)
        }
        self.recognizer = recognizer
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { return report(.audio("no input device"), generation: generation) }
        removeTap()
        let request = request
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.withLockUnchecked { $0?.append(buffer) }
        }
        hasTap = true
        do {
            engine.prepare()
            try engine.start()
        } catch {
            removeTap()
            return report(.audio(error.localizedDescription), generation: generation)
        }
        isListening = true
        onProblem?(nil)
        startTask()
    }

    private func removeTap() {
        guard hasTap else { return }
        engine.inputNode.removeTap(onBus: 0)
        hasTap = false
    }

    private func endRequest() {
        request.withLockUnchecked {
            $0?.endAudio()
            $0 = nil
        }
    }

    private func startTask() {
        guard isListening, let recognizer else { return }
        let stretch = SFSpeechAudioBufferRecognitionRequest()
        stretch.shouldReportPartialResults = true
        stretch.requiresOnDeviceRecognition = true
        stretch.contextualStrings = [parser.wakeWord] + parser.language.phrases.flatMap(\.words)
        request.withLockUnchecked { $0 = stretch }
        parser.reset()
        let current = generation
        task = recognizer.recognitionTask(with: stretch) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, current == self.generation else { return }
                if let result { self.handle(result) }
                if error != nil || result?.isFinal == true { self.startNextTask(generation: current) }
            }
        }
    }

    private func handle(_ result: SFSpeechRecognitionResult) {
        let transcript = result.bestTranscription.formattedString
        onHeard?(transcript)
        settle?.cancel()
        held = nil
        act(on: transcript, settled: result.isFinal)
        guard parser.isHolding else { return }
        held = transcript
        let waited = DispatchWorkItem { [weak self] in self?.actOnHeldWords() }
        settle = waited
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: waited)
    }

    private func act(on transcript: String, settled: Bool) {
        let commands = parser.consume(transcript, settled: settled)
        for command in commands where isNew(command) { onCommand?(command) }
        if !commands.isEmpty, !settled { endRequest() }
    }

    private func actOnHeldWords() {
        settle?.cancel()
        settle = nil
        guard let transcript = held else { return }
        held = nil
        act(on: transcript, settled: true)
    }

    private func startNextTask(generation current: Int) {
        task = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if current == self.generation { self.startTask() }
        }
    }

    private func isNew(_ command: AppCommand) -> Bool {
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
