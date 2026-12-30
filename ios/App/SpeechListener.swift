import AVFoundation
import Speech

/// Hört fortlaufend zu und liefert Teil-Transkripte. Erkennung ausschließlich auf dem Gerät.
///
/// Apple nennt für SFSpeechRecognizer eine Grenze von einer Minute je Erkennungsauftrag. Der Auftrag wird
/// deshalb vorher erneuert, das Mikrofon läuft dabei durch.
@MainActor
final class SpeechListener {
    enum Failure: LocalizedError {
        case microphoneDenied, speechDenied, notOnDevice, noInput

        var errorDescription: String? {
            switch self {
            case .microphoneDenied: "Mikrofon nicht erlaubt. Einstellungen → Apps → EchoShot → Mikrofon."
            case .speechDenied: "Spracherkennung nicht erlaubt. Einstellungen → Apps → EchoShot → Spracherkennung."
            case .notOnDevice: "Deutsche Spracherkennung ist auf diesem iPhone nicht geladen. Einstellungen → Allgemein → Tastatur → Diktierfunktion einschalten und Deutsch laden. Die Timer-Tasten funktionieren trotzdem."
            case .noInput: "Kein Mikrofon verfügbar. Läuft gerade ein Anruf?"
            }
        }
    }

    var onTranscript: ((String, Bool) -> Void)?
    /// Wird nur aufgerufen, wenn das Zuhören von außen beendet wurde, nicht nach stop().
    var onStop: ((String?) -> Void)?

    private static let taskLifetime: Duration = .seconds(50)
    private static let maximumQuickFailures = 5

    private let engine = AVAudioEngine()
    private let sink = AudioSink()
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var renewal: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var isRunning = false
    /// Ergebnisse älterer Aufträge werden daran erkannt und verworfen.
    private var generation = 0
    private var taskStarted = ContinuousClock.now
    private var quickFailures = 0

    func start() async throws {
        guard !isRunning else { return }
        guard await AVAudioApplication.requestRecordPermission() else { throw Failure.microphoneDenied }
        guard await Self.requestSpeechPermission() else { throw Failure.speechDenied }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE")),
              recognizer.supportsOnDeviceRecognition else { throw Failure.notOnDevice }
        self.recognizer = recognizer

        do {
            try startAudio()
        } catch {
            stopAudio()
            throw error
        }
        isRunning = true
        quickFailures = 0
        observe()
        beginNewUtterance()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        generation += 1
        renewal?.cancel()
        endTask()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        stopAudio()
    }

    func beginNewUtterance() {
        guard isRunning, let recognizer else { return }
        generation += 1
        let current = generation
        endTask()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        request.addsPunctuation = false
        request.contextualStrings = ["Foto", "Mache ein Foto", "Selfie", "Sekunden", "Stopp", "Abbrechen", "Kamera wechseln"]
        sink.request = request
        taskStarted = .now
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in self?.received(text, isFinal: isFinal, failed: failed, generation: current) }
        }
        renewal?.cancel()
        renewal = Task { [weak self] in
            try? await Task.sleep(for: Self.taskLifetime)
            if !Task.isCancelled { self?.beginNewUtterance() }
        }
    }

    private func received(_ text: String?, isFinal: Bool, failed: Bool, generation: Int) {
        guard isRunning, generation == self.generation else { return }
        if let text, !text.isEmpty {
            quickFailures = 0
            onTranscript?(text, isFinal)
        }
        // onTranscript kann bereits einen neuen Auftrag gestartet haben.
        guard isFinal || failed, generation == self.generation else { return }
        if failed, ContinuousClock.now - taskStarted < .seconds(1) {
            quickFailures += 1
            if quickFailures >= Self.maximumQuickFailures {
                return end("Die Spracherkennung reagiert gerade nicht. Bitte noch einmal einschalten.")
            }
        }
        renewal?.cancel()
        renewal = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { self?.beginNewUtterance() }
        }
    }

    private func end(_ reason: String) {
        stop()
        onStop?(reason)
    }

    private func endTask() {
        sink.request?.endAudio()
        sink.request = nil
        task?.cancel()
        task = nil
    }

    // MARK: Audio

    private func startAudio() throws {
        let session = AVAudioSession.sharedInstance()
        // HFP: Mit AirPods kommt der Befehl auch aus größerer Entfernung an.
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers])
        try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true)
        try startEngine()
    }

    private func startEngine() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Failure.noInput }
        input.removeTap(onBus: 0)
        Self.installTap(on: input, format: format, sink: sink)
        engine.prepare()
        try engine.start()
    }

    private func stopAudio() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
    }

    /// nonisolated: Der Tap läuft auf dem Audio-Thread und darf nicht an den Main Actor gebunden sein.
    private nonisolated static func installTap(on node: AVAudioInputNode, format: AVAudioFormat, sink: AudioSink) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in sink.request?.append(buffer) }
    }

    private nonisolated static func requestSpeechPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    private func observe() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
                MainActor.assumeIsolated { self?.end("Sprachsteuerung unterbrochen, zum Beispiel durch einen Anruf. Zum Fortsetzen antippen.") }
            },
            // Zum Beispiel AirPods verbunden oder getrennt: Das Aufnahmeformat ändert sich.
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restartAfterRouteChange() }
            },
        ]
    }

    private func restartAfterRouteChange() {
        guard isRunning else { return }
        engine.stop()
        do {
            try startEngine()
            beginNewUtterance()
        } catch {
            end(error.localizedDescription)
        }
    }
}

/// Übergibt Tonpuffer vom Audio-Thread an den jeweils aktuellen Erkennungsauftrag.
private final class AudioSink: @unchecked Sendable {
    private let lock = NSLock()
    private var current: SFSpeechAudioBufferRecognitionRequest?

    var request: SFSpeechAudioBufferRecognitionRequest? {
        get { lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }
}
