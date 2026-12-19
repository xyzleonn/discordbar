import Foundation

/// Typed RPC client over the IPC socket. Correlates requests by nonce.
actor RPCClient {
    nonisolated let events: AsyncStream<RPCEvent>
    private let eventContinuation: AsyncStream<RPCEvent>.Continuation

    private var connection: SocketConnection?
    private var readTask: Task<Void, Never>?
    private var pending: [String: CheckedContinuation<Data, Error>] = [:]
    private var connectedUserID: String?
    private var readyWaiter: CheckedContinuation<DiscordIdentity, Error>?
    private var disconnectHandler: (@Sendable () -> Void)?

    init() {
        let (stream, cont) = AsyncStream.makeStream(of: RPCEvent.self)
        events = stream
        eventContinuation = cont
    }

    var isConnected: Bool { connection != nil }

    /// Called when an active connection ends on its own (not after `disconnect()`).
    func setDisconnectHandler(_ handler: @escaping @Sendable () -> Void) {
        disconnectHandler = handler
    }

    func connect(clientID: String) async throws -> DiscordIdentity {
        disconnect()
        let conn = try SocketConnection.connectToDiscord()
        connection = conn
        readTask = Task { [weak self] in
            do {
                for try await frame in conn.frames { await self?.handle(frame, from: conn) }
                await self?.connectionEnded(conn, error: nil)
            } catch {
                await self?.connectionEnded(conn, error: error)
            }
        }
        let hs = try Self.encoder.encode(Handshake(clientId: clientID))
        try conn.send(opcode: Opcode.handshake.rawValue, payload: hs)
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<DiscordIdentity, Error>) in
            readyWaiter = cont
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(10))
                await self?.readyTimeout(for: conn)
            }
        }
    }

    func disconnect() {
        connection?.close()
        connection = nil
        connectedUserID = nil
        readTask?.cancel()
        readTask = nil
        failAll(RPCError.notConnected)
    }

    /// Sends a command and decodes `data`. Throws if Discord returns no data.
    func request<A: Encodable, R: Decodable>(
        _ cmd: String, args: A, as type: R.Type, timeout: Duration = .seconds(10)
    ) async throws -> R {
        guard let value = try await requestOptional(cmd, args: args, as: type, timeout: timeout) else {
            throw RPCError.decoding("\(cmd) returned no data")
        }
        return value
    }

    /// Like `request`, but `data: null` (e.g. not in a voice channel) yields nil.
    func requestOptional<A: Encodable, R: Decodable>(
        _ cmd: String, evt: String? = nil, args: A, as type: R.Type, timeout: Duration = .seconds(10)
    ) async throws -> R? {
        guard let conn = connection else { throw RPCError.notConnected }
        let nonce = UUID().uuidString
        let payload = try Self.encoder.encode(RPCRequest(cmd: cmd, args: args, nonce: nonce, evt: evt))
        let data: Data = try await withCheckedThrowingContinuation { cont in
            pending[nonce] = cont
            do {
                try conn.send(opcode: Opcode.frame.rawValue, payload: payload)
            } catch {
                pending.removeValue(forKey: nonce)?.resume(throwing: error)
                return
            }
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                await self?.requestTimeout(nonce)
            }
        }
        do {
            return try Self.decoder.decode(RPCMessage<R>.self, from: data).data
        } catch {
            throw RPCError.decoding("\(cmd): \(error.localizedDescription)")
        }
    }

    func subscribe(_ event: String) async throws {
        _ = try await requestOptional("SUBSCRIBE", evt: event, args: EmptyArgs(), as: SubscribeData.self)
    }

    // MARK: Internals

    private static var encoder: JSONEncoder { RPCCoding.encoder }
    private static var decoder: JSONDecoder { RPCCoding.decoder }

    private func handle(_ frame: Frame, from conn: SocketConnection) {
        guard conn === connection else { return }
        switch Opcode(rawValue: frame.opcode) {
        case .ping:
            try? conn.send(opcode: Opcode.pong.rawValue, payload: frame.payload)
        case .close:
            let info = try? Self.decoder.decode(CloseData.self, from: frame.payload)
            connectionEnded(conn, error: RPCError.closed(code: info?.code, message: info?.message))
        case .frame:
            handleMessage(frame.payload, from: conn)
        case .handshake, .pong, .none:
            break // ignore
        }
    }

    private func handleMessage(_ payload: Data, from conn: SocketConnection) {
        // Malformed JSON or unknown shapes are ignored, never fatal.
        guard let env = try? Self.decoder.decode(RPCEnvelope.self, from: payload) else { return }
        if let nonce = env.nonce, let cont = pending.removeValue(forKey: nonce) {
            if env.evt == "ERROR" {
                let err = (try? Self.decoder.decode(RPCMessage<ServerErrorData>.self, from: payload))?.data
                cont.resume(throwing: RPCError.server(code: err?.code, message: err?.message ?? "unknown"))
            } else {
                cont.resume(returning: payload)
            }
        } else if env.evt == "READY" {
            guard let waiter = readyWaiter else { return }
            readyWaiter = nil
            if let user = (try? Self.decoder.decode(RPCMessage<ReadyData>.self, from: payload))?.data?.user,
               Credentials.isValidClientID(user.id) {
                connectedUserID = user.id
                waiter.resume(returning: user)
            } else {
                waiter.resume(throwing: RPCError.decoding("READY did not identify a Discord account"))
            }
        } else if env.evt == RPCEventName.currentUserUpdate {
            if let activeID = connectedUserID,
               let newID = (try? Self.decoder.decode(RPCMessage<DiscordIdentity>.self, from: payload))?.data?.id,
               Credentials.isValidClientID(newID), newID != activeID {
                connectionEnded(conn, error: AuthError.accountChanged)
            }
        } else if let evt = env.evt, evt != "ERROR" {
            eventContinuation.yield(RPCEvent(name: evt, raw: payload))
        }
    }

    private func connectionEnded(_ conn: SocketConnection, error: Error?) {
        guard conn === connection else { return }
        connection = nil
        connectedUserID = nil
        conn.close()
        failAll(error ?? RPCError.closed(code: nil, message: nil))
        disconnectHandler?()
    }

    private func failAll(_ error: Error) {
        readyWaiter?.resume(throwing: error)
        readyWaiter = nil
        let all = pending
        pending.removeAll()
        for cont in all.values { cont.resume(throwing: error) }
    }

    private func requestTimeout(_ nonce: String) {
        pending.removeValue(forKey: nonce)?.resume(throwing: RPCError.timeout)
    }

    private func readyTimeout(for conn: SocketConnection) {
        guard conn === connection else { return }
        readyWaiter?.resume(throwing: RPCError.timeout)
        readyWaiter = nil
    }
}
