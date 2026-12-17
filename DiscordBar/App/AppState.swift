import Observation

/// Single source of truth for the UI. Views render only; they never touch RPC.
enum ConnectionState: Equatable {
    case notConfigured
    case discordNotRunning
    case authorizing
    case idle
    case inVoice(channel: String, muted: Bool, deafened: Bool)
    case error(String)
}

@Observable
@MainActor
final class AppState {
    var connection: ConnectionState = .notConfigured
}
