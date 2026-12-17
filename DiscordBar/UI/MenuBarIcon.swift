import SwiftUI

/// Menu bar glyph per state. Template rendering follows the menu bar appearance.
struct MenuBarIcon: View {
    let state: ConnectionState

    enum Glyph: Hashable {
        case clyde(filled: Bool)
        case system(String)
    }

    var body: some View {
        Group {
            switch Self.glyph(for: state) {
            case .clyde(let filled): Image(nsImage: ClydeGlyph.image(filled: filled))
            case .system(let name): Image(systemName: name)
            }
        }
        .accessibilityLabel(Self.label(for: state))
    }

    nonisolated static func glyph(for state: ConnectionState) -> Glyph {
        switch state {
        case .idle, .authorizing: .clyde(filled: true)
        case .notConfigured, .discordNotRunning, .error: .clyde(filled: false)
        case .inVoice(_, _, let deafened) where deafened: .system("headphones.slash")
        case .inVoice(_, let muted, _): .system(muted ? "mic.slash.fill" : "mic.fill")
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
