# DiscordBar

A small native macOS menu bar app that controls your running Discord desktop client through Discord's official local RPC (IPC) API.

- **Idle:** glyph in the menu bar; click for your latest pings.
- **In a call:** the icon shows live muted / unmuted / deafened; click for Mute, Deafen and Quit Call.
- Discord keeps running normally in the background.

Swift, SwiftUI (`MenuBarExtra`), macOS 14+, no third-party dependencies, no telemetry.

## Rules this app follows
- Only the official local RPC with **your own** Developer App. No user token, selfbot, client modding or scraping.
- Client secret and tokens live in the macOS Keychain only: never in code, logs, UserDefaults or git.
- Network is used only for Discord's OAuth token endpoint.

## Setup
1. Open the [Developer Portal](https://discord.com/developers/applications) and create a **New Application**.
2. OAuth2 → Redirects: add `http://localhost` and save.
3. Copy the **Application ID** (General Information) and **Reset Secret** (OAuth2).
4. Start DiscordBar and paste both into the setup screen. Use the account that owns the app.
5. Approve the dialog Discord shows once.

The scopes `rpc`, `rpc.voice.read`, `rpc.voice.write`, `rpc.notifications.read` are restricted by Discord. They work for the owner of the app (and members of its tester list, up to 50). Other people cannot use your app.

## Build
Needs Xcode 16+ (developed with Xcode 27).

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # if xcode-select points at the Command Line Tools
xcodebuild -project DiscordBar.xcodeproj -scheme DiscordBar -derivedDataPath build build
open build/Build/Products/Debug/DiscordBar.app
xcodebuild -project DiscordBar.xcodeproj -scheme DiscordBar -derivedDataPath build test
```

## Architecture
```
IPC/      SocketConnection, FrameCodec   unix socket, framing, no polling
Discord/  RPCClient, AuthManager, Models typed client, OAuth + token refresh
App/      AppState, SessionModel         single source of truth, pure state machine
Services/ KeychainStore, PingStore, Backoff, LaunchAtLogin
UI/       views only, no RPC knowledge
```
States: `notConfigured`, `discordNotRunning`, `authorizing`, `idle`, `inVoice(channel, mute, deaf)`, `error`.
Reconnect uses exponential backoff (1 s up to 30 s) and also reacts to Discord launching and to the Mac waking from sleep.

## Known limitations
- **Pings need Discord to raise a notification.** Under *Do Not Disturb*, in muted channels, or with that chat open and focused, Discord sends no `NOTIFICATION_CREATE`, so nothing shows up here. There is no history from before the app started.
- **Voice settings lock.** Discord lets only one RPC app change voice settings. After DiscordBar changes mute/deafen, other RPC apps lose that ability, and Discord may restore the previous settings when DiscordBar disconnects.
- **Unsigned dev builds are slow on the Keychain.** Without a stable code signature the first Keychain read after each launch can take several seconds, and macOS may ask for permission after every rebuild. A stable signature (Apple ID team in Xcode, or a local code-signing certificate) avoids this.
- Launch at Login may not register for unsigned builds.
- Disconnecting the account deletes local credentials; it does not revoke the grant at Discord (do that under User Settings → Authorized Apps).

## Manual test checklist
- [ ] Join a call: icon switches to the microphone, menu shows channel and timer
- [ ] Mute and Deafen from the app; the icon follows
- [ ] Mute in Discord itself; the icon updates immediately
- [ ] Switch channel: name updates, timer restarts
- [ ] Quit Call from the app and from Discord
- [ ] Quit Discord, start it again: reconnects without a click
- [ ] Put the Mac to sleep during a call, wake it: state recovers
- [ ] Receive a DM (status Online, Discord in background): shows in the menu
- [ ] Revoke the token (Authorized Apps): app asks to authorize again
- [ ] Settings: previews on/off, Launch at Login, Disconnect Account
- [ ] Idle CPU stays near 0 %

## Not in v1
Replying to messages, video/screenshare, volume sliders, global hotkeys, multiple accounts, Linux/Windows.
