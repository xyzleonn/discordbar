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
    @ObservationIgnored private var supervisorTask: Task<Void, Never>?
    @ObservationIgnored private var sleepTask: Task<Void, Never>?
    @ObservationIgnored private var connectionLost = false
    @ObservationIgnored private var lostWaiter: CheckedContinuation<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        Task { [weak self] in
            await self?.rpc.setDisconnectHandler {
                Task { @MainActor in self?.noteConnectionLost() }
            }
        }
        observeSystemEvents()
    }

    // MARK: Setup and account

    /// Auto-connect on launch when credentials exist.
    func startIfConfigured() async {
        // Keychain access can be slow, so keep it off the main thread.
        let auth = self.auth
        let hasSecret = await Task.detached { auth.hasSecret }.value
        guard Credentials.isValidClientID(clientID), hasSecret else {
            model.phase = .notConfigured
            return
        }
        connect()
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
        connect()
    }

    func editCredentials() {
        stopSupervisor()
        model.disconnected(.notConfigured)
    }

    /// Deletes secret and tokens from the Keychain and drops the connection.
    func disconnectAccount() async {
        stopSupervisor()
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

    /// (Re)starts the connection supervisor. Safe to call at any time.
    func connect() {
        stopSupervisor()
        supervisorTask = Task { await self.supervise() }
    }

    private func stopSupervisor() {
        supervisorTask?.cancel()
        supervisorTask = nil
        sleepTask?.cancel()
        lostWaiter?.resume()
        lostWaiter = nil
    }

    /// Connects, waits until the connection drops, then reconnects with backoff.
    /// No polling: it sleeps on a timer or on the socket closing.
    private func supervise() async {
        var backoff = Backoff()
        while !Task.isCancelled {
            connectionLost = false
            model.disconnected(.authorizing)
            do {
                try await connectOnce()
                backoff.reset()
                await waitUntilLost()
                logger.info("connection lost, reconnecting")
            } catch {
                if Task.isCancelled { return }
                await rpc.disconnect()
                if Task.isCancelled { return }
                logger.error("connect failed: \(error.localizedDescription, privacy: .public)")
                switch RetryPolicy.decide(error) {
                case .fatal(let phase):
                    model.disconnected(phase)
                    return
                case .retry(let phase):
                    model.disconnected(phase)
                }
            }
            if Task.isCancelled { return }
            await sleep(backoff.next())
        }
    }

    private func connectOnce() async throws {
        logger.info("connecting")
        let applicationID = clientID
        let identity = try await rpc.connect(clientID: applicationID)
        let name = try await auth.authenticate(rpc: rpc, identity: identity, clientID: applicationID) { line in
            logger.info("auth: \(line, privacy: .public)")
        }
        try Task.checkCancellation()
        logger.info("authenticated as \(name, privacy: .private)")
        eventTask?.cancel()
        let events = rpc.events
        eventTask = Task { [weak self] in
            for await event in events { await self?.handle(event) }
        }
        // Some Discord builds keep the socket open on a user change.
        do {
            try await rpc.subscribe(RPCEventName.currentUserUpdate)
        } catch RPCError.server {
            // Older clients may not expose this event; socket disconnect still triggers reconnect.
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
    }

    private func noteConnectionLost() {
        connectionLost = true
        lostWaiter?.resume()
        lostWaiter = nil
    }

    private func waitUntilLost() async {
        if !connectionLost {
            await withCheckedContinuation { lostWaiter = $0 }
        }
        connectionLost = false
    }

    private func sleep(_ seconds: TimeInterval) async {
        let task = Task<Void, Never> { _ = try? await Task.sleep(for: .seconds(seconds)) }
        sleepTask = task
        await task.value
        sleepTask = nil
    }

    // MARK: System events

    private func observeSystemEvents() {
        let nc = NSWorkspace.shared.notificationCenter
        observers.append(nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemDidWake() }
        })
        observers.append(nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.applicationDidLaunch(bundleID: id) }
        })
    }

    /// After sleep the socket is usually dead: drop it and reconnect now.
    private func systemDidWake() {
        guard supervisorTask != nil else { return }
        logger.info("system woke")
        noteConnectionLost()
        sleepTask?.cancel()
    }

    /// Don't wait out the backoff when Discord starts. The socket needs a moment to appear.
    private func applicationDidLaunch(bundleID: String?) {
        guard bundleID == Self.discordBundleID, supervisorTask != nil, model.phase == .discordNotRunning else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            self?.sleepTask?.cancel()
        }
    }

    private static let discordBundleID = "com.hnc.Discord"

    func clearPings() { pings.clear() }

    func openDiscord() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.discordBundleID) else { return }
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
