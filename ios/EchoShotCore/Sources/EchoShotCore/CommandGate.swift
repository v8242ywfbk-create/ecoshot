import Foundation

/// Entscheidet, wann ein vorläufiges Transkript als Befehl gilt.
///
/// Die Spracherkennung liefert „Foto in fünf“, bevor „Foto in fünfzehn Sekunden“ fertig gesprochen ist.
/// Ein Befehl wird deshalb erst ausgeführt, wenn er eine kurze Zeit unverändert geblieben ist.
/// „Stopp“ und als endgültig gemeldete Ergebnisse gelten sofort.
public struct CommandGate {
    private var pending: (command: VoiceCommand, transcript: String, since: TimeInterval)?

    public init() {}

    static func settleTime(for command: VoiceCommand) -> TimeInterval {
        switch command {
        case .stop: return 0
        case .shoot(seconds: 0): return 1.0
        case .unclear, .outOfRange: return 1.2
        case .shoot, .switchCamera: return 0.7
        }
    }

    public mutating func feed(_ transcript: String, isFinal: Bool, now: TimeInterval) -> VoiceCommand? {
        guard let command = CommandParser.parse(transcript) else {
            pending = nil
            return nil
        }
        if pending?.transcript != transcript || pending?.command != command {
            pending = (command, transcript, now)
        }
        if isFinal { return take() }
        return tick(now: now)
    }

    /// Regelmäßig aufrufen, damit ein Befehl auch ohne neues Teilergebnis fällig wird.
    public mutating func tick(now: TimeInterval) -> VoiceCommand? {
        guard let pending, now - pending.since >= Self.settleTime(for: pending.command) else { return nil }
        return take()
    }

    public mutating func reset() { pending = nil }

    private mutating func take() -> VoiceCommand? {
        defer { pending = nil }
        return pending?.command
    }
}
