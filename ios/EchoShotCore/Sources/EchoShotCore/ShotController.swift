import Foundation
import Observation

@MainActor
public protocol PhotoCamera: AnyObject {
    /// Nimmt ein Foto auf und legt es in der Mediathek ab.
    func capture() async throws
    func switchCamera()
}

@MainActor
public protocol CountdownCues: AnyObject {
    /// Einmal pro verbleibender Sekunde.
    func countdown(remaining: Int)
}

/// Ablaufsteuerung: Befehl -> Countdown -> Auslösen. Ohne UIKit, damit sie sich ohne Gerät testen lässt.
@MainActor
@Observable
public final class ShotController {
    public enum Phase: Equatable {
        case idle
        case countdown(remaining: Int, total: Int)
        case capturing
    }

    public private(set) var phase: Phase = .idle
    public private(set) var message = ""
    public private(set) var shotCount = 0

    @ObservationIgnored private let camera: PhotoCamera
    @ObservationIgnored private let cues: CountdownCues
    @ObservationIgnored private var deadline: TimeInterval = 0

    public init(camera: PhotoCamera, cues: CountdownCues) {
        self.camera = camera
        self.cues = cues
    }

    public func handle(_ command: VoiceCommand, now: TimeInterval) async {
        switch command {
        case .shoot(seconds: 0):
            await capture()
        case .shoot(let seconds):
            guard phase != .capturing else { return }
            deadline = now + TimeInterval(seconds)
            phase = .countdown(remaining: seconds, total: seconds)
            message = "Foto in \(seconds) \(seconds == 1 ? "Sekunde" : "Sekunden")"
            cues.countdown(remaining: seconds)
        case .stop:
            cancel()
        case .switchCamera:
            guard phase != .capturing else { return }
            camera.switchCamera()
            message = "Kamera gewechselt"
        case .outOfRange:
            message = "Bitte 1 bis 60 Sekunden"
        case .unclear:
            message = "Dauer nicht verstanden. Sag zum Beispiel „Foto in 10 Sekunden“."
        }
    }

    public func cancel() {
        guard case .countdown = phase else { return }
        phase = .idle
        message = "Countdown abgebrochen"
    }

    /// Mehrmals pro Sekunde aufrufen. Rechnet mit der Uhr statt mit Ticks, verspätete Aufrufe verschieben das Foto nicht.
    public func tick(now: TimeInterval) async {
        guard case .countdown(let shown, let total) = phase else { return }
        let left = deadline - now
        if left <= 0 {
            await capture()
            return
        }
        let remaining = Int(left.rounded(.up))
        if remaining < shown {
            phase = .countdown(remaining: remaining, total: total)
            cues.countdown(remaining: remaining)
        }
    }

    private func capture() async {
        guard phase != .capturing else { return }
        phase = .capturing
        do {
            try await camera.capture()
            shotCount += 1
            message = "Foto gesichert"
        } catch {
            message = "Kein Foto: \(error.localizedDescription)"
        }
        phase = .idle
    }
}
