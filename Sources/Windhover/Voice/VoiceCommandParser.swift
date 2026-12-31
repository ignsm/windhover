import Foundation

extension AppCommand {
    static let spoken: [AppCommand] = [.recentre, .zoomIn, .zoomOut, .toggleStabilization, .stop, .start]
}

enum VoiceLanguage: String, Codable, CaseIterable, Identifiable {
    case english, russian
    var id: String { rawValue }
    var title: String { self == .english ? "English" : "Russian" }
    var locale: Locale { Locale(identifier: self == .english ? "en-US" : "ru-RU") }

    static var preferred: VoiceLanguage {
        Locale.preferredLanguages.first?.hasPrefix("ru") == true ? .russian : .english
    }

    var wakeWords: [String] {
        self == .english ? ["windhover", "wind hover", "windhaver", "wind over"] : ["виндховер", "винд ховер", "виндховир", "винтховер"]
    }

    var phrases: [(command: AppCommand, words: [String])] {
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

    var examples: [(command: AppCommand, phrase: String)] {
        let wake = self == .english ? "Windhover" : "Виндховер"
        return phrases.map { ($0.command, "\(wake), \($0.words[0])") }
    }
}

struct VoiceCommandParser {
    let language: VoiceLanguage
    var needsWakeWord = true
    private var handledWakeWords = 0
    private var handledText = ""

    init(language: VoiceLanguage, needsWakeWord: Bool = true) {
        self.language = language
        self.needsWakeWord = needsWakeWord
    }

    mutating func reset() {
        handledWakeWords = 0
        handledText = ""
    }

    mutating func consume(_ transcript: String) -> [AppCommand] {
        let text = transcript.lowercased()
        let wakes = wakePositions(in: text)
        if !text.hasPrefix(handledText) { reset() }
        var commands: [AppCommand] = []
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
        let ordered = found.sorted {
            $0.lowerBound != $1.lowerBound ? $0.lowerBound < $1.lowerBound : $0.upperBound > $1.upperBound
        }
        var distinct: [Range<String.Index>] = []
        for range in ordered where distinct.last.map({ range.lowerBound >= $0.upperBound }) ?? true {
            distinct.append(range)
        }
        return distinct
    }

    private func command(in tail: Substring) -> AppCommand? {
        let window = tail.prefix(40)
        var best: (position: Substring.Index, command: AppCommand)?
        for entry in language.phrases {
            for word in entry.words {
                guard let range = window.range(of: word) else { continue }
                if best == nil || range.lowerBound < best!.position { best = (range.lowerBound, entry.command) }
            }
        }
        return best?.command
    }
}
