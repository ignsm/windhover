import Foundation

enum VoiceCommand: String, CaseIterable {
    case recentre, zoomIn, zoomOut, toggleStabilization, stop, start
}

enum VoiceLanguage: String, Codable, CaseIterable, Identifiable {
    case english, russian
    var id: String { rawValue }
    var title: String { self == .english ? "English" : "Russian" }
    var locale: Locale { Locale(identifier: self == .english ? "en-US" : "ru-RU") }

    static var preferred: VoiceLanguage {
        Locale.preferredLanguages.first?.hasPrefix("ru") == true ? .russian : .english
    }

    /// The word that must come before a command, and how the recogniser may spell it.
    var wakeWords: [String] {
        self == .english ? ["luma", "looma", "lumar", "luna"] : ["люма", "лума", "люмо", "юма"]
    }

    var phrases: [(command: VoiceCommand, words: [String])] {
        switch self {
        case .english: [
            (.zoomOut, ["zoom out", "farther", "further", "smaller", "push back"]),
            (.zoomIn, ["zoom in", "closer", "bigger", "larger"]),
            (.recentre, ["recenter", "re-center", "center", "centre"]),
            (.toggleStabilization, ["stabilization", "stabilisation", "stabilize"]),
            (.stop, ["stop", "hide"]),
            (.start, ["start", "show"]),
        ]
        case .russian: [
            (.zoomOut, ["дальше", "отдали", "отодвинь", "меньше", "мельче", "зум аут"]),
            (.zoomIn, ["ближе", "приблизь", "больше", "крупнее", "зум ин"]),
            (.recentre, ["центр", "по центру", "сброс", "ресентер", "рисентер", "ресентр", "рецентр"]),
            (.toggleStabilization, ["стабилизац"]),
            (.stop, ["стоп", "скрой", "выключи"]),
            (.start, ["старт", "покажи", "включи"]),
        ]
        }
    }

    /// One example phrase per command, for the settings screen.
    var examples: [(command: VoiceCommand, phrase: String)] {
        let wake = self == .english ? "Luma" : "Люма"
        return phrases.map { ($0.command, "\(wake), \($0.words[0])") }
    }
}

/// Finds commands in a transcript that keeps growing as the recogniser hears
/// more. A command counts only right after the wake word, and each wake word
/// fires at most once however often the transcript is revised.
struct VoiceCommandParser {
    let language: VoiceLanguage
    /// Off when a held key already says the words are meant for the app.
    var needsWakeWord = true
    private var handledWakeWords = 0
    /// Transcript up to the end of the last command acted on.
    private var handledText = ""

    init(language: VoiceLanguage, needsWakeWord: Bool = true) {
        self.language = language
        self.needsWakeWord = needsWakeWord
    }

    /// Call when a new recognition task starts with an empty transcript.
    mutating func reset() {
        handledWakeWords = 0
        handledText = ""
    }

    mutating func consume(_ transcript: String) -> [VoiceCommand] {
        let text = transcript.lowercased()
        let wakes = wakePositions(in: text)
        // After a pause the recogniser may begin a new transcript; what was handled in the old one is gone.
        if !text.hasPrefix(handledText) { reset() }
        var commands: [VoiceCommand] = []
        for (index, wake) in wakes.enumerated() where index >= handledWakeWords {
            let end = index + 1 < wakes.count ? wakes[index + 1].lowerBound : text.endIndex
            guard let command = command(in: text[wake.upperBound..<end]) else { break }
            commands.append(command)
            handledWakeWords = index + 1
            handledText = String(text[..<end])
        }
        return commands
    }

    private func wakePositions(in text: String) -> [Range<String.Index>] {
        guard needsWakeWord else { return [text.startIndex..<text.startIndex] }
        var found: [Range<String.Index>] = []
        for word in language.wakeWords {
            var start = text.startIndex
            while let range = text.range(of: word, range: start..<text.endIndex) {
                found.append(range)
                start = range.upperBound
            }
        }
        // Spellings overlap ("lumar" holds "luma"), so keep one match per spoken word: the longest.
        let ordered = found.sorted {
            $0.lowerBound != $1.lowerBound ? $0.lowerBound < $1.lowerBound : $0.upperBound > $1.upperBound
        }
        var distinct: [Range<String.Index>] = []
        for range in ordered where distinct.last.map({ range.lowerBound >= $0.upperBound }) ?? true {
            distinct.append(range)
        }
        return distinct
    }

    /// The command whose phrase comes first within a few words of the wake word.
    private func command(in tail: Substring) -> VoiceCommand? {
        let window = tail.prefix(40)
        var best: (position: Substring.Index, command: VoiceCommand)?
        for entry in language.phrases {
            for word in entry.words {
                guard let range = window.range(of: word) else { continue }
                if best == nil || range.lowerBound < best!.position { best = (range.lowerBound, entry.command) }
            }
        }
        return best?.command
    }
}
