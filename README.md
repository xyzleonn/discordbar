<div align="center">

<img src="docs/img/banner.png" alt="DiscordBar: dein Discord-Call in der Menüleiste" width="1000">

[**Download ↓**](https://github.com/xyzleonn/discordbar/releases/latest) · [**Selbst bauen ↓**](#bauen)

<p>
  <img src="https://img.shields.io/badge/Swift-0e1521?style=flat-square&logo=swift&logoColor=white" alt="Swift">
  <img src="https://img.shields.io/badge/SwiftUI-0e1521?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Discord_RPC-0e1521?style=flat-square&logo=discord&logoColor=white" alt="Discord RPC">
  <img src="https://img.shields.io/badge/macOS_14+-0e1521?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/License-MIT-0e1521?style=flat-square" alt="MIT">
</p>

</div>

Eine kleine Menüleisten-App für den Discord-Desktop-Client. Sie spricht über Discords offizielle lokale
RPC-Schnittstelle mit dem laufenden Client, mit deiner eigenen Developer-App. Discord läuft dabei ganz normal im
Hintergrund.

- **Im Leerlauf** zeigt das Icon ein schlichtes Chat-Glyph. Ein Klick öffnet die letzten Pings.
- **Im Call** zeigt das Icon live, ob du stumm, hörbar oder taub geschaltet bist. Ein Klick öffnet Channel,
  Call-Dauer, Mute, Deafen und Quit Call.
- **Beide Richtungen:** Schaltest du in Discord selbst stumm, ändert sich das Icon sofort.
- **Läuft allein weiter:** Discord beenden, neu starten oder den Mac schlafen legen verbindet die App
  automatisch neu, ohne dauernd nachzufragen.

## Bauen

Du brauchst macOS 14 oder neuer und Xcode 16 oder neuer. Es gibt keine Abhängigkeiten.

```bash
git clone https://github.com/xyzleonn/discordbar.git
cd discordbar
xcodebuild -project DiscordBar.xcodeproj -scheme DiscordBar -derivedDataPath build build
open build/Build/Products/Debug/DiscordBar.app
```

Zeigt `xcode-select` auf die Command Line Tools, setz vorher
`export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. Die Tests laufen mit `xcodebuild … test`.
Das ZIP unter [Releases](https://github.com/xyzleonn/discordbar/releases) enthält den macOS-Build für Apple Silicon und Intel. Der Build ist ad-hoc signiert, aber nicht von Apple notarisiert.

## Einrichten

Beim ersten Start führt dich die App durch die Schritte:

1. Im [Developer Portal](https://discord.com/developers/applications) eine **New Application** anlegen.
2. Unter OAuth2 → Redirects `http://localhost` eintragen und speichern.
3. Die **Application ID** kopieren und unter OAuth2 ein **Secret** erzeugen.
4. Beides im Setup-Fenster der App einfügen und den Dialog bestätigen, den Discord einmal zeigt.

Die benötigten Scopes (`rpc`, `rpc.voice.read`, `rpc.voice.write`, `rpc.notifications.read`) sind bei Discord
eingeschränkt. Sie funktionieren für den Besitzer der App und für bis zu 50 eingetragene Tester. Eine fremde
Person kann deine App nicht benutzen.

## Datenschutz und Sicherheit

- Nur Discords **offizielle** lokale RPC-Schnittstelle mit deiner eigenen App. Kein User-Token, kein Selfbot, kein
  Client-Modding, kein Scraping.
- Client Secret, Access Token und Refresh Token liegen **nur im macOS-Schlüsselbund**. Nie im Code, in Logs, in
  `UserDefaults` oder in Git.
- Keine Telemetrie. Das Netzwerk wird nur für Discords OAuth-Endpunkt gebraucht, um den Login-Code gegen ein
  Token zu tauschen, es zu erneuern und vorhandene Freigaben einmalig einem Konto zuzuordnen.
- Beim Kontowechsel nutzt Discord Bar getrennte Freigaben je Discord-Konto und Application ID. Ein noch nicht autorisiertes Konto braucht einmalig eine Freigabe.
- Pings liegen nur im Arbeitsspeicher (höchstens 50) und gehen beim Beenden verloren.
- „Reset Discord Setup“ in den Einstellungen löscht Secret und alle lokal gespeicherten Freigaben aus dem Schlüsselbund. Die Freigabe bei Discord
  bleibt bestehen, widerrufen kannst du sie unter Benutzereinstellungen → Autorisierte Apps.

## Wie es gebaut ist

```text
IPC/       SocketConnection, FrameCodec     Unix-Socket und Framing, ohne Polling
Discord/   RPCClient, AuthManager, Models   typisierter Client, OAuth mit Token-Erneuerung
App/       AppState, SessionModel           eine Quelle der Wahrheit, reine Zustandsmaschine
Services/  KeychainStore, PingStore, …      Schlüsselbund, Pings, Backoff, Autostart
UI/        nur Ansichten, kennen kein RPC
```

Zustände: `notConfigured`, `discordNotRunning`, `authorizing`, `idle`, `inVoice` und `error`. Die
Wiederverbindung wartet mit Backoff von 1 bis 30 Sekunden, reagiert aber sofort, wenn Discord startet oder der Mac
aufwacht. Im Leerlauf liegt die CPU bei etwa 0 %.

## Grenzen

- **Pings brauchen eine Discord-Benachrichtigung.** Bei „Nicht stören“, in stummen Channels oder wenn genau dieser
  Chat offen ist, schickt Discord kein Ereignis. Einen Verlauf von vor dem App-Start gibt es nicht.
- **Voice-Einstellungen sind exklusiv.** Ändert DiscordBar Mute oder Deafen, sperrt Discord das für andere
  RPC-Apps und kann die vorigen Werte beim Trennen wiederherstellen.
- **Ad-hoc signierte und unsignierte Builds sind beim Schlüsselbund langsam.** Ohne stabile Signatur dauert der erste
  Zugriff nach dem Start einige Sekunden, und macOS fragt nach jedem Neubau erneut nach. Mit deinem Team in Xcode ist
  das weg.
- „Beim Login starten“ klappt bei ad-hoc signierten oder unsignierten Builds womöglich nicht.
- Nicht in v1: Nachrichten beantworten, Video und Bildschirmfreigabe, Lautstärkeregler, globale Hotkeys, parallele
  Sitzungen mit mehreren Konten, Linux und Windows.

## Disclaimer

DiscordBar ist ein unabhängiges Projekt und steht in keiner Verbindung zu Discord Inc. Der Name Discord gehört
seinem Inhaber, das Chat-Glyph ist eine eigene Zeichnung.

## Lizenz

[MIT](LICENSE)
