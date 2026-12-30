# iPhone-App ohne eigenen Mac bauen

GitHub Actions stellt die Macs. Für öffentliche Repositories sind die Standard-Runner kostenlos; `macos-26` bringt
Xcode 26 mit, das Apple seit dem 28. April 2026 für Uploads verlangt.

- `.github/workflows/ci.yml`: baut und testet bei jedem Push. Braucht kein Apple-Konto.
- `.github/workflows/testflight.yml`: signiert und lädt zu TestFlight hoch. Braucht die Einrichtung unten.

Der TestFlight-Workflow ist vorbereitet, aber noch **nie mit echten Zugangsdaten gelaufen**.

## Einmalige Einrichtung (alles am iPhone oder im Browser)

1. **Apple Developer Program** beitreten: 99 USD im Jahr, für Privatpersonen über die App „Apple Developer“ auf dem
   iPhone. Bei Privatpersonen erscheint der bürgerliche Name als Verkäufer im App Store.
2. **App-Kennung** anlegen: [developer.apple.com/account](https://developer.apple.com/account) → Identifiers → App IDs,
   zum Beispiel `de.deinname.appname`. Keine Zusatzfunktionen ankreuzen. Die Kennung ist später nicht änderbar.
3. **App anlegen:** [App Store Connect](https://appstoreconnect.apple.com) → Apps → Neue App, mit dieser Kennung.
4. **API-Schlüssel:** App Store Connect → Benutzer und Zugriff → Integrationen → Team-Schlüssel, Rolle **Admin**
   (nötig, damit Apple das Zertifikat in der Cloud verwaltet). Die `.p8`-Datei lässt sich nur einmal laden.
5. **GitHub:** Settings → Environments → `testflight` anlegen.
   - Unter „Required reviewers“ dich selbst eintragen, dann startet kein Upload ohne deine Freigabe.
   - Secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (ganzer Dateiinhalt), `APPLE_TEAM_ID`
   - Variable: `APP_BUNDLE_ID` (Kennung aus Schritt 2)

Zertifikate, Profile und Schlüsselbund entfallen, weil Apple die Signatur in der Cloud verwaltet.
Die `.p8`-Datei gehört nie ins Repository, es ist öffentlich.

## Version hochladen

Tag setzen und pushen, zum Beispiel `ios-v0.1.0`. Der Knopf „Run workflow“ erscheint erst, wenn der Workflow auf
`main` liegt. Danach dich in App Store Connect → TestFlight als internen Tester eintragen und die App „TestFlight“ auf
dem iPhone laden. Ein Build läuft 90 Tage.

## Auf dem echten iPhone prüfen

Der Simulator hat keine Kamera, und Spracherkennung dort sagt nichts über echte Geräte aus.

- [ ] Deutsch auf dem Gerät: Sprachsteuerung startet im Flugmodus
- [ ] Reichweite des Mikrofons bei 1, 3 und 5 m, drinnen und draußen, mit und ohne AirPods
- [ ] Verzögerung zwischen „Foto in 5 Sekunden“ und Beginn des Countdowns
- [ ] Der Countdown-Ton stört die Erkennung von „Stopp“ nicht
- [ ] Zuhören über mindestens 5 Minuten (der Erkennungsauftrag wird alle 50 Sekunden erneuert)
- [ ] Fehlauslösungen bei 10 Minuten normaler Unterhaltung
- [ ] Anruf, Siri, AirPods verbinden und trennen, App wechseln, Bildschirm sperren
- [ ] Fotos in Mediathek: Ausrichtung hoch und quer, Vorder- und Rückkamera
- [ ] Leuchte blinkt mit der Rückkamera bei 3 und 2 Sekunden
- [ ] „Hey Siri, starte EchoShot“ öffnet die App und schaltet das Zuhören ein
- [ ] Akku und Wärme nach 10 Minuten

## Grenzen von iOS

- **Nur im Vordergrund:** Im Hintergrund oder bei gesperrtem Bildschirm gibt iOS Apps keine Kamera. EchoShot hält dann alles an und hört nach der Rückkehr weiter zu.
- **Eine Minute je Erkennungsauftrag** nennt Apple für `SFSpeechRecognizer`. EchoShot erneuert den Auftrag vorher.
- **Aufnahmeanzeige:** iOS zeigt den orangefarbenen Punkt, solange das Mikrofon läuft. Die Prüfrichtlinie 2.5.14 verlangt zusätzlich eine deutliche Anzeige in der App.
- **Anrufe** unterbrechen das Mikrofon. Danach muss man die Sprachsteuerung wieder antippen.
