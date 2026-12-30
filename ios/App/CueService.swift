import AVFoundation
import EchoShotCore

/// Countdown-Signale, die man auch einige Meter entfernt wahrnimmt: Ton und in den letzten Sekunden Licht.
@MainActor
final class CueService: CountdownCues {
    private let camera: any AppCamera
    private let normal = CueService.tone(frequency: 660)
    private let last = CueService.tone(frequency: 990)

    init(camera: any AppCamera) { self.camera = camera }

    func countdown(remaining: Int) {
        let player = remaining <= 3 ? last : normal
        player?.currentTime = 0
        player?.play()
        // Nicht in der letzten Sekunde, damit die Leuchte die Belichtung nicht stört.
        if (2...3).contains(remaining) { camera.blink() }
    }

    private static func tone(frequency: Double) -> AVAudioPlayer? {
        let rate = 44_100.0, count = Int(rate * 0.09)
        var samples = Data(capacity: count * 2)
        for i in 0..<count {
            let fade = min(1, Double(min(i, count - i)) / 400) // gegen Knacken an den Rändern
            let value = Int16(sin(2 * .pi * frequency * Double(i) / rate) * fade * 26_000)
            withUnsafeBytes(of: value.littleEndian) { samples.append(contentsOf: $0) }
        }
        func bytes<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        var wav = Data("RIFF".utf8) + bytes(UInt32(36 + samples.count)) + Data("WAVEfmt ".utf8)
        wav += bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(1))
        wav += bytes(UInt32(rate)) + bytes(UInt32(rate) * 2) + bytes(UInt16(2)) + bytes(UInt16(16))
        wav += Data("data".utf8) + bytes(UInt32(samples.count)) + samples
        let player = try? AVAudioPlayer(data: wav, fileTypeHint: AVFileType.wav.rawValue)
        player?.prepareToPlay()
        return player
    }
}
