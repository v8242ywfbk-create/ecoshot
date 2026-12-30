import AppIntents

/// „Hey Siri, starte EchoShot“: öffnet die App und schaltet die Sprachsteuerung ein.
struct StartListeningIntent: AppIntent {
    static let title: LocalizedStringResource = "Sprachsteuerung starten"
    static let description = IntentDescription("Öffnet die Kamera und hört auf Foto-Befehle.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppModel.shared.requestListening()
        return .result()
    }
}

struct EchoShotShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartListeningIntent(),
            phrases: ["Starte \(.applicationName)", "Selfie mit \(.applicationName)", "Foto mit \(.applicationName)"],
            shortTitle: "Sprachsteuerung",
            systemImageName: "mic.fill"
        )
    }
}
