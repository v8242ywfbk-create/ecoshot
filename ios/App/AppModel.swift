import EchoShotCore
import Observation
import UIKit

/// Verbindet Kamera, Spracherkennung und Ablaufsteuerung mit der Oberfläche.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    /// Danach schaltet sich das Mikrofon ohne Befehl selbst ab (Akku und Privatsphäre).
    private static let listeningTimeout: TimeInterval = 10 * 60

    let camera: any AppCamera
    let controller: ShotController
    private(set) var isListening = false
    private(set) var transcript = ""
    private(set) var problem: String?

    @ObservationIgnored private let listener = SpeechListener()
    @ObservationIgnored private var gate = CommandGate()
    @ObservationIgnored private var lastActivity: TimeInterval = 0
    @ObservationIgnored private var resumeListening = false
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var loop: Task<Void, Never>?

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private init() {
        #if targetEnvironment(simulator)
        let camera = SimulatorCamera()
        #else
        let camera = CameraService()
        #endif
        self.camera = camera
        controller = ShotController(camera: camera, cues: CueService(camera: camera))
        listener.onTranscript = { [weak self] text, isFinal in self?.heard(text, isFinal: isFinal) }
        listener.onStop = { [weak self] reason in self?.listeningEnded(reason) }
    }

    func activate() {
        guard !isActive else { return }
        isActive = true
        Task {
            do {
                try await camera.start()
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
            if resumeListening, isActive { await startListening() }
        }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    func deactivate() {
        guard isActive else { return }
        isActive = false
        loop?.cancel()
        resumeListening = isListening
        controller.cancel()
        stopListening()
        camera.stop()
    }

    func toggleListening() {
        if isListening { stopListening() } else { Task { await startListening() } }
    }

    /// Auch Einstieg für Siri und Kurzbefehle: startet, sobald die App im Vordergrund ist.
    func requestListening() async {
        if isActive { await startListening() } else { resumeListening = true }
    }

    func run(_ command: VoiceCommand) {
        lastActivity = now
        problem = nil // sonst verdeckt ein alter Hinweis die Rückmeldung zum Befehl
        Task { await controller.handle(command, now: now) }
    }

    private func startListening() async {
        guard !isListening, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        resumeListening = false
        do {
            try await listener.start()
            // Während der Berechtigungsabfrage kann die App in den Hintergrund gegangen sein.
            guard isActive else { return listener.stop() }
            isListening = true
            problem = nil
            transcript = ""
            lastActivity = now
            UIApplication.shared.isIdleTimerDisabled = true
        } catch {
            problem = error.localizedDescription
        }
    }

    private func stopListening() {
        listener.stop()
        listeningEnded(nil)
    }

    private func listeningEnded(_ reason: String?) {
        isListening = false
        gate.reset()
        UIApplication.shared.isIdleTimerDisabled = false
        if let reason { problem = reason }
    }

    private func heard(_ text: String, isFinal: Bool) {
        transcript = text
        if let command = gate.feed(text, isFinal: isFinal, now: now) { fire(command) }
    }

    private func fire(_ command: VoiceCommand) {
        // Neues Transkript beginnen, sonst löst derselbe Satz beim nächsten Teilergebnis erneut aus.
        listener.beginNewUtterance()
        run(command)
    }

    private func tick() async {
        if let command = gate.tick(now: now) { fire(command) }
        await controller.tick(now: now)
        if isListening, controller.phase == .idle, now - lastActivity > Self.listeningTimeout {
            stopListening()
            problem = "Sprachsteuerung nach 10 Minuten ohne Befehl ausgeschaltet."
        }
    }
}
