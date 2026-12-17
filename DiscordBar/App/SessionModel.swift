import Foundation

/// Pure model behind the UI state machine. No I/O, fully unit-testable.
struct SessionModel: Equatable {
    enum Phase: Equatable {
        case notConfigured, discordNotRunning, authorizing, connected
        case error(String)
    }

    var phase: Phase = .notConfigured
    private(set) var channel: ChannelInfo?
    private(set) var callStartedAt: Date?
    var muted = false
    var deafened = false

    var state: ConnectionState {
        switch phase {
        case .notConfigured: return .notConfigured
        case .discordNotRunning: return .discordNotRunning
        case .authorizing: return .authorizing
        case .error(let message): return .error(message)
        case .connected:
            guard let channel else { return .idle }
            return .inVoice(channel: channel.name ?? "Call", muted: muted, deafened: deafened)
        }
    }

    /// The call timer restarts only when the channel actually changes.
    mutating func setChannel(_ new: ChannelInfo?, now: Date = Date()) {
        if new?.id != channel?.id { callStartedAt = new == nil ? nil : now }
        channel = new
    }

    mutating func apply(_ settings: VoiceSettings) {
        if let mute = settings.mute { muted = mute }
        if let deaf = settings.deaf { deafened = deaf }
    }

    /// Connection lost: forget everything tied to the old session.
    mutating func disconnected(_ phase: Phase) {
        self.phase = phase
        channel = nil
        callStartedAt = nil
    }
}
