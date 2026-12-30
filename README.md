# EchoShot

Selbstauslöser per Sprachbefehl: Sag „Mache ein Foto in 5 Sekunden“, dann läuft ein Countdown und die Kamera löst aus.

| Teil | Ort | Stand |
| --- | --- | --- |
| Web-Fassung | `index.html`, `web/` | läuft über GitHub Pages in Safari und Chrome |
| iPhone-App | `ios/` | SwiftUI, ab iOS 17, noch nicht auf einem echten iPhone geprüft |
| Gemeinsame Testfälle für Sprachbefehle | `shared/command-cases.json` | gelten für beide Fassungen |

## Befehle

„Foto in 5 Sekunden“ · „Mach ein Foto in einer halben Minute“ · „Foto sofort“ · „Kamera wechseln“ · „Stopp“

Erlaubt sind 1 bis 60 Sekunden. Ist die Dauer unklar, löst die App nicht aus, sondern fragt nach.

## Entwickeln

```
node --test                                 # Web-Parser, überall
swift test --package-path ios/EchoShotCore  # iOS-Logik, macOS
```

Neue Befehle: zuerst einen Fall in `shared/command-cases.json` ergänzen, dann `web/command-parser.js` **und**
`CommandParser.swift` anpassen. Ein Mac ist nicht nötig, GitHub Actions baut und testet bei jedem Push.
Weg aufs iPhone: [docs/ios-build.md](docs/ios-build.md).

## Datenschutz

- **iPhone-App:** Spracherkennung nur auf dem Gerät. Ist Deutsch dort nicht verfügbar, bleibt die Sprachsteuerung aus, statt Ton an Server zu senden. Kein Konto, keine Statistik, Ton wird nicht gespeichert.
- **Web-Fassung:** Die Spracherkennung übernimmt der Browser und überträgt den Ton je nach Browser an dessen Anbieter.
