import Foundation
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

    // Phase 1 spike (temporary, replaced by SetupView in phase 5)
    var clientID: String = UserDefaults.standard.string(forKey: "clientID") ?? "123456789012345678" {
        didSet { UserDefaults.standard.set(clientID, forKey: "clientID") }
    }
    var spikeLog: [String] = []
    var spikeRunning = false
    @ObservationIgnored private let rpc = RPCClient()
    @ObservationIgnored private let auth = AuthManager()

    func saveSecret(_ secret: String) {
        do {
            try auth.keychain.setString(secret, account: AuthManager.secretAccount)
            spikeLog.append("Secret saved to Keychain")
        } catch {
            spikeLog.append("Keychain: \(error.localizedDescription)")
        }
    }

    func runSpike() async {
        guard !spikeRunning else { return }
        spikeRunning = true
        defer { spikeRunning = false }
        spikeLog = []
        do {
            spikeLog.append("Connecting…")
            try await rpc.connect(clientID: clientID)
            spikeLog.append("READY received")
            let name = try await auth.authenticate(rpc: rpc, clientID: clientID) { line in
                Task { @MainActor in self.spikeLog.append(line) }
            }
            spikeLog.append("Authenticated as \(name)")
            let vs: VoiceSettings = try await rpc.request("GET_VOICE_SETTINGS", args: EmptyArgs(), as: VoiceSettings.self)
            spikeLog.append("Voice settings: mute=\(vs.mute.map(String.init) ?? "?") deaf=\(vs.deaf.map(String.init) ?? "?")")
        } catch {
            spikeLog.append("Error: \(error.localizedDescription)")
        }
    }
}
