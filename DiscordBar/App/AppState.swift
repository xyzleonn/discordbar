import AppKit
import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.leon.DiscordBar", category: "state")

/// What the menu bar UI shows. Derived from `SessionModel`.
enum ConnectionState: Equatable {
    case notConfigured
    case discordNotRunning
    case authorizing
    case idle
    case inVoice(channel: String, muted: Bool, deafened: Bool)
    case error(String)
}

/// Single source of truth for the UI. Views render only; they never touch RPC.
@Observable
@MainActor
final class AppState {
    private(set) var model = SessionModel()
    private(set) var pings = PingStore()
    var connection: ConnectionState { model.state }

    /// Not secret, so it may live in UserDefaults. The secret and tokens stay in the Keychain.
    private(set) var clientID: String = UserDefaults.standard.string(forKey: "clientID") ?? ""
    var showSettings = false
    private(set) var actionError: String?
    private(set) var launchAtLogin = LaunchAtLogin.isEnabled
    private(set) var launchAtLoginError: String?
    private(set) var isConnecting = false

    var showPingPreviews: Bool = UserDefaults.standard.object(forKey: "showPingPreviews") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showPingPreviews, forKey: "showPingPreviews") }
    }

    @ObservationIgnored private let rpc = RPCClient()
    @ObservationIgnored private let auth = AuthManager()
    @ObservationIgnored private var eventTask: Task<Void, Never>?

    // MARK: Setup and account

    /// Auto-connect on launch when credentials exist.
    func startIfConfigured() async {
        guard Credentials.isValidClientID(clientID), auth.hasSecret else {
            model.phase = .notConfigured
            return
        }
        await start()
    }

    var hasSavedSecret: Bool { auth.hasSecret }

    /// An empty `secret` keeps the secret already in the Keychain.
    func completeSetup(clientID newID: String, secret: String) async {
        let id = newID.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Credentials.isValidClientID(id), !secret.isEmpty || auth.hasSecret else { return }
        if !secret.isEmpty {
            do {
                try auth.keychain.setString(secret, account: AuthManager.secretAccount)
            } catch {
                model.disconnected(.error(error.localizedDescription))
                return
            }
        }
        clientID = id
        UserDefaults.standard.set(id, forKey: "clientID")
        await start()
    }

    func editCredentials() {
        model.disconnected(.notConfigured)
    }

    /// Deletes secret and tokens from the Keychain and drops the connection.
    func disconnectAccount() async {
        eventTask?.cancel()
        await rpc.disconnect()
        do {
            try auth.disconnectAccount()
            pings.clear()
            showSettings = false
            model.disconnected(.notConfigured)
        } catch {
            model.disconnected(.error("Could not clear Keychain: \(error.localizedDescription)"))
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.set(enabled)
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        launchAtLogin = LaunchAtLogin.isEnabled
    }

    // MARK: Connection

    func start() async {
        guard !isConnecting else { return }
        isConnecting = true
        defer { isConnecting = false }
        model.disconnected(.authorizing)
        do {
            logger.info("connecting")
            try await rpc.connect(clientID: clientID)
            let name = try await auth.authenticate(rpc: rpc, clientID: clientID) { line in
                logger.info("auth: \(line, privacy: .public)")
            }
            logger.info("authenticated as \(name, privacy: .private)")
            eventTask?.cancel()
            let events = rpc.events
            eventTask = Task { [weak self] in
                for await event in events { await self?.handle(event) }
            }
            try await rpc.subscribe(RPCEventName.voiceSettingsUpdate)
            try await rpc.subscribe(RPCEventName.voiceChannelSelect)
            do {
                try await rpc.subscribe(RPCEventName.notificationCreate)
            } catch {
                // Pings are optional; voice control keeps working without them.
                logger.error("NOTIFICATION_CREATE subscribe failed: \(error.localizedDescription, privacy: .public)")
            }
            model.phase = .connected
            try await refreshVoiceSettings()
            try await refreshChannel()
        } catch SocketError.noSocketFound {
            model.disconnected(.discordNotRunning)
        } catch AuthError.missingSecret {
            model.disconnected(.notConfigured)
        } catch {
            logger.error("start failed: \(error.localizedDescription, privacy: .public)")
            model.disconnected(.error(error.localizedDescription))
        }
    }

    func clearPings() { pings.clear() }

    func openDiscord() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.hnc.Discord") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Voice controls

    var callStartedAt: Date? { model.callStartedAt }

    func toggleMute() async {
        await perform("Mute") { try await self.setVoice(VoiceSettingsArgs(mute: !self.model.muted)) }
    }

    func toggleDeafen() async {
        await perform("Deafen") { try await self.setVoice(VoiceSettingsArgs(deaf: !self.model.deafened)) }
    }

    func leaveCall() async {
        await perform("Quit call") {
            _ = try await self.rpc.requestOptional(
                "SELECT_VOICE_CHANNEL", args: SelectVoiceChannelArgs(channelId: nil), as: ChannelInfo.self)
            self.model.setChannel(nil)
        }
    }

    private func setVoice(_ args: VoiceSettingsArgs) async throws {
        let settings: VoiceSettings = try await rpc.request("SET_VOICE_SETTINGS", args: args, as: VoiceSettings.self)
        model.apply(settings)
    }

    private func perform(_ what: String, _ action: () async throws -> Void) async {
        do {
            try await action()
            actionError = nil
        } catch {
            actionError = "\(what) failed: \(error.localizedDescription)"
        }
    }

    // MARK: Events

    private func handle(_ event: RPCEvent) async {
        switch event.name {
        case RPCEventName.voiceSettingsUpdate:
            if let settings = try? RPCCoding.decoder.decode(RPCMessage<VoiceSettings>.self, from: event.raw).data {
                model.apply(settings)
            }
        case RPCEventName.voiceChannelSelect:
            try? await refreshChannel()
        case RPCEventName.notificationCreate:
            if let data = try? RPCCoding.decoder.decode(RPCMessage<NotificationData>.self, from: event.raw).data,
               let ping = Ping(data) {
                pings.add(ping)
            }
        default:
            break // unknown events are ignored
        }
    }

    private func refreshVoiceSettings() async throws {
        let settings: VoiceSettings = try await rpc.request("GET_VOICE_SETTINGS", args: EmptyArgs(), as: VoiceSettings.self)
        model.apply(settings)
    }

    private func refreshChannel() async throws {
        let channel = try await rpc.requestOptional("GET_SELECTED_VOICE_CHANNEL", args: EmptyArgs(), as: ChannelInfo.self)
        model.setChannel(channel)
    }
}
