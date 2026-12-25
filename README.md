<div align="center">

<img src="docs/img/banner.png" alt="DiscordBar: your Discord call in the menu bar" width="1000">

[**Download ↓**](https://github.com/xyzleonn/discordbar/releases/latest) · [**Build it yourself ↓**](#building)

<p>
  <img src="https://img.shields.io/badge/Swift-0e1521?style=flat-square&logo=swift&logoColor=white" alt="Swift">
  <img src="https://img.shields.io/badge/SwiftUI-0e1521?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Discord_RPC-0e1521?style=flat-square&logo=discord&logoColor=white" alt="Discord RPC">
  <img src="https://img.shields.io/badge/macOS_14+-0e1521?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/License-MIT-0e1521?style=flat-square" alt="MIT">
</p>

</div>

A lightweight menu bar app for the Discord desktop client. It talks to the running client over Discord's
official local RPC interface using your own Developer App, while Discord keeps running normally in the
background.

- **When idle,** the icon shows a simple chat glyph. Clicking it opens recent pings.
- **In a call,** the icon shows live whether you are muted, unmuted, or deafened. Clicking it opens the
  channel name, call duration, Mute, Deafen, and Quit Call.
- **Two-way sync:** muting yourself in Discord updates the icon immediately.
- **Stays out of your way:** quitting or restarting Discord, or waking your Mac from sleep, reconnects
  automatically without constant prompts.

## Building

You need macOS 14 or later and Xcode 16 or later. There are no external dependencies.

```bash
git clone https://github.com/xyzleonn/discordbar.git
cd discordbar
xcodebuild -project DiscordBar.xcodeproj -scheme DiscordBar -derivedDataPath build build
open build/Build/Products/Debug/DiscordBar.app
```

If `xcode-select` points to the Command Line Tools, first run
`export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. Run the tests with `xcodebuild … test`.
The ZIP under [Releases](https://github.com/xyzleonn/discordbar/releases) contains the macOS build for
Apple Silicon and Intel. It is ad-hoc signed, not notarized by Apple.

## Setup

On first launch, the app walks you through the steps:

1. Create a **New Application** in the [Developer Portal](https://discord.com/developers/applications).
2. Under OAuth2 → Redirects, add `http://localhost` and save.
3. Copy the **Application ID** and generate a **Secret** under OAuth2.
4. Paste both into the app's setup window and confirm the prompt Discord shows once.

The required scopes (`rpc`, `rpc.voice.read`, `rpc.voice.write`, `rpc.notifications.read`) are restricted
by Discord. They work for the app owner and up to 50 registered testers—someone else cannot use your app.

## Privacy and Security

- Uses only Discord's **official** local RPC interface with your own app. No user tokens, no selfbots, no
  client modding, no scraping.
- Client Secret, Access Token, and Refresh Token are stored **only in the macOS Keychain**—never in code,
  logs, `UserDefaults`, or Git.
- No telemetry. The network is used solely for Discord's OAuth endpoint to exchange the login code for a
  token, refresh it, and associate existing authorizations with an account once.
- When switching accounts, DiscordBar keeps separate authorizations per Discord account and Application ID.
  An unauthorized account simply needs a one-time approval.
- Pings are kept in memory only (at most 50) and discarded on quit.
- “Reset Discord Setup” in Settings deletes the secret and all locally stored authorizations from the
  Keychain. The authorization on Discord remains; you can revoke it under User Settings → Authorized Apps.

## How it is built

```text
IPC/       SocketConnection, FrameCodec     Unix socket and framing, no polling
Discord/   RPCClient, AuthManager, Models   typed client, OAuth with token refresh
App/       AppState, SessionModel           single source of truth, pure state machine
Services/  KeychainStore, PingStore, …      Keychain, pings, backoff, launch at login
UI/        views only, unaware of RPC
```

States: `notConfigured`, `discordNotRunning`, `authorizing`, `idle`, `inVoice`, and `error`. Reconnection
backs off from 1 to 30 seconds, but reacts immediately when Discord launches or the Mac wakes up. Idle CPU
usage is roughly 0 %.

## Limitations

- **Pings require a Discord notification.** In Do Not Disturb, muted channels, or while that exact chat is
  open, Discord emits no event. History from before app launch is not available.
- **Voice settings are exclusive.** When DiscordBar toggles Mute or Deafen, Discord locks them against other
  RPC apps and may restore the previous values on disconnect.
- **Unsigned builds are slow with the Keychain.** Without a stable signature, first access after launch takes
  a few seconds, and macOS prompts again after every rebuild. Signing with your team in Xcode eliminates this.
- “Launch at login” may not work reliably on unsigned builds.
- Not in v1: replying to messages, video and screen sharing, volume controls, global hotkeys, concurrent
  multi-account sessions, Linux, and Windows.

## Disclaimer

DiscordBar is an independent project and is not affiliated with Discord Inc. The Discord name belongs to its
owner; the chat glyph is original artwork.

## License

[MIT](LICENSE)
