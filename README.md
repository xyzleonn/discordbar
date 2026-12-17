# DiscordBar

Native macOS menu bar app that controls the local Discord desktop client via its official RPC (IPC) API. Work in progress; see phases in the master prompt.

## Build
```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project DiscordBar.xcodeproj -scheme DiscordBar -derivedDataPath build build
```
