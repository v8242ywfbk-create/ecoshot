import Foundation

public enum VoiceCommand: Equatable, Sendable {
    /// 0 Sekunden = sofort auslösen.
    case shoot(seconds: Int)
    case stop
    case switchCamera
    case outOfRange(seconds: Int)
    /// Foto-Befehl erkannt, Dauer aber nicht verstanden.
    case unclear
}

/// Deutsche Sprachbefehle -> Kommando. Gegenstück zu web/command-parser.js.
/// Beide Fassungen werden gegen shared/command-cases.json geprüft: Änderungen immer an beiden vornehmen.
public enum CommandParser {
    public static let allowedSeconds = 1...60

    // So viele Wörter um das Foto-Wort herum gehören noch zum Befehl.
    private static let wordsBefore = 6
    private static let wordsAfter = 9

    private static let ones = [
        "ein": 1, "zwei": 2, "drei": 3, "vier": 4, "fünf": 5, "fuenf": 5, "sechs": 6, "sieben": 7, "acht": 8, "neun": 9,
    ]
    private static let tens = [
        "zwanzig": 20, "dreißig": 30, "dreissig": 30, "vierzig": 40, "fünfzig": 50, "fuenfzig": 50,
        "sechzig": 60, "siebzig": 70, "achtzig": 80, "neunzig": 90,
    ]
    private static let fixed = [
        "null": 0, "eins": 1, "eine": 1, "einer": 1, "einem": 1, "einen": 1, "zwo": 2, "zehn": 10, "elf": 11,
        "zwölf": 12, "zwoelf": 12, "dreizehn": 13, "vierzehn": 14, "fünfzehn": 15, "fuenfzehn": 15,
        "sechzehn": 16, "siebzehn": 17, "achtzehn": 18, "neunzehn": 19, "hundert": 100,
    ]
    private static let stopWords: Set = ["stopp", "stop", "abbrechen", "abbruch"]
    private static let photoWords: Set = [
        "foto", "fotos", "photo", "photos", "bild", "bilder", "aufnahme", "aufnahmen", "selfie", "selfies",
    ]
    private static let photoVerbs = ["fotografier", "auslös", "knips"]
    private static let actionVerbs = ["mach", "schieß", "schiess", "nimm"]
    private static let nowWords: Set = ["jetzt", "sofort", "bitte"]
    private static let switchWords: Set = ["wechseln", "wechsel", "wechsle", "andere", "umdrehen", "umschalten"]

    public static func parse(_ text: String) -> VoiceCommand? {
        let words = tokenize(text)
        let photo = words.lastIndex(where: isPhoto) ?? -1
        let stop = words.lastIndex(where: stopWords.contains) ?? -1
        let camera = words.lastIndex(of: "kamera") ?? -1

        // Es gilt der zuletzt gesprochene Befehl.
        if stop > photo, stop > camera { return .stop }
        if camera > photo {
            let near = words[max(0, camera - 2)..<min(words.count, camera + 3)]
            return near.contains(where: switchWords.contains) ? .switchCamera : nil
        }
        guard photo >= 0 else { return nil }

        let from = max(0, photo - wordsBefore, stop + 1)
        let to = min(words.count, photo + 1 + wordsAfter)
        let close = words[max(from, photo - 3)..<photo] + words[(photo + 1)..<min(words.count, photo + 3)]
        if close.contains(where: { $0 == "nicht" || $0.hasPrefix("kein") }) { return .stop }

        switch duration(in: words, from: photo + 1, to: to) ?? duration(in: words, from: from, to: photo) {
        case .unclear?:
            return .unclear
        case .seconds(let seconds)?:
            return allowedSeconds.contains(seconds) ? .shoot(seconds: seconds) : .outOfRange(seconds: seconds)
        case nil:
            // Ohne Dauer nur auslösen, wenn es wirklich nach einer Aufforderung klingt.
            let isRequest = words.count <= 2
                || photoVerbs.contains(where: words[photo].hasPrefix)
                || words[from..<to].contains { word in
                    nowWords.contains(word) || actionVerbs.contains(where: word.hasPrefix)
                }
            return isRequest ? .shoot(seconds: 0) : nil
        }
    }

    private enum Duration {
        case seconds(Int)
        case unclear
    }

    private static func isPhoto(_ word: String) -> Bool {
        photoWords.contains(word) || photoVerbs.contains(where: word.hasPrefix)
    }

    private static func duration(in words: [String], from: Int, to: Int) -> Duration? {
        guard from < to else { return nil }
        for i in from..<to {
            if let factor = unit(words[i]) {
                guard i > from else { return .unclear }
                if words[i - 1].hasPrefix("halbe") { return .seconds(factor / 2) }
                return number(words[i - 1]).map { .seconds($0 * factor) } ?? .unclear
            }
            // „Foto in zehn“ ohne Einheit, aber nur am Satzende
            if words[i] == "in", i + 2 == words.count, let n = number(words[i + 1]) {
                return .seconds(n)
            }
        }
        return nil
    }

    private static func unit(_ word: String) -> Int? {
        switch word {
        case "sekunde", "sekunden", "sek", "s": return 1
        case "minute", "minuten", "min": return 60
        default: return nil
        }
    }

    private static func number(_ word: String) -> Int? {
        if word.count <= 4, let n = Int(word) { return n }
        if let n = fixed[word] ?? ones[word] ?? tens[word] { return n }
        if let und = word.range(of: "und"),
           let one = ones[String(word[..<und.lowerBound])],
           let ten = tens[String(word[und.upperBound...])] {
            return one + ten
        }
        return nil
    }

    private static func tokenize(_ text: String) -> [String] {
        let text = text.precomposedStringWithCanonicalMapping.lowercased()
        let words = text.matches(of: /[0-9]+[.,][0-9]+|[0-9]+|[a-zäöüß]+/).map { String($0.output) }
        return words.flatMap { word -> [String] in
            for suffix in ["sekunden", "sekunde", "minuten", "minute"]
            where word.hasSuffix(suffix) && word.count > suffix.count {
                return [String(word.dropLast(suffix.count)), suffix]
            }
            return [word]
        }
    }
}
