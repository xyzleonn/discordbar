import SwiftUI

/// Picks the menu content for the current state.
struct RootMenuView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if state.showSettings, state.connection != .notConfigured {
            SettingsView()
        } else {
            switch state.connection {
            case .notConfigured:
                SetupView()
            case .inVoice(let channel, let muted, let deafened):
                VoiceMenuView(channel: channel, muted: muted, deafened: deafened)
            case .idle:
                IdleMenuView()
            case .authorizing, .discordNotRunning, .error:
                StatusView(connection: state.connection)
            }
        }
    }
}
