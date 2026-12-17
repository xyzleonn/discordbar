import SwiftUI

/// Menu bar glyph per state. Template rendering follows the menu bar appearance.
struct MenuBarIcon: View {
    let state: ConnectionState

    var body: some View {
        Image(systemName: Self.symbol(for: state))
            .accessibilityLabel(Self.label(for: state))
    }

    nonisolated static func symbol(for state: ConnectionState) -> String {
        switch state {
        case .idle, .authorizing: "bubble.left.fill"
        case .notConfigured, .discordNotRunning, .error: "bubble.left"
        case .inVoice(_, _, let deafened) where deafened: "headphones.slash"
        case .inVoice(_, let muted, _): muted ? "mic.slash.fill" : "mic.fill"
        }
    }

    nonisolated static func label(for state: ConnectionState) -> String {
        switch state {
        case .notConfigured: "DiscordBar, not set up"
        case .discordNotRunning: "DiscordBar, Discord not running"
        case .authorizing: "DiscordBar, authorizing"
        case .idle: "DiscordBar, not in a call"
        case .error: "DiscordBar, error"
        case .inVoice(_, _, let deafened) where deafened: "In call, deafened"
        case .inVoice(_, let muted, _): muted ? "In call, muted" : "In call, unmuted"
        }
    }
}
