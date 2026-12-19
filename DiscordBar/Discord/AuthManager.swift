import Foundation

enum AuthError: Error, LocalizedError {
    case missingSecret
    case accountChanged
    case token(Int, String)

    var errorDescription: String? {
        switch self {
        case .missingSecret: "No client secret saved"
        case .accountChanged: "The active Discord account changed during authentication"
        case .token(let status, let code): "Discord OAuth returned \(status): \(code)"
        }
    }

    var isInvalidGrant: Bool {
        guard case .token(400, "invalid_grant") = self else { return false }
        return true
    }
}

enum Credentials {
    /// Discord snowflake: digits only, 17-20 long.
    static func isValidClientID(_ s: String) -> Bool {
        (17...20).contains(s.count) && s.allSatisfy(\.isASCII) && s.allSatisfy(\.isNumber)
    }
}

struct Tokens: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date

    var needsRefresh: Bool { expiresAt < Date().addingTimeInterval(60) }
}

/// The current account comes from Discord's IPC READY, not a username or the last account used.
struct AccountTokenKey: Hashable, Sendable {
    let applicationID: String
    let userID: String
    var storageKey: String { "\(applicationID):\(userID)" }
}

/// OAuth flow for local RPC. Cache bindings by both application and Discord user.
struct AuthManager: Sendable {
    static let scopes = ["rpc", "identify", "rpc.voice.read", "rpc.voice.write", "rpc.notifications.read"]
    static let redirectURI = "http://localhost"
    static let secretAccount = "clientSecret"
    static let tokensAccount = "tokens" // pre-multi-account format, migrated only after Discord identifies it
    static let accountTokensAccount = "accountTokensV1"

    private static let keychainLock = NSLock()
    var keychain = KeychainStore()

    func loadTokens(for key: AccountTokenKey) throws -> Tokens? {
        try Self.keychainLock.withLock { try readAccountTokens()[key.storageKey] }
    }

    func saveTokens(_ tokens: Tokens, for key: AccountTokenKey) throws {
        try Self.keychainLock.withLock {
            try Task.checkCancellation()
            var entries = try readAccountTokens()
            entries[key.storageKey] = tokens
            try keychain.set(JSONEncoder().encode(entries), account: Self.accountTokensAccount)
        }
    }

    private func readAccountTokens() throws -> [String: Tokens] {
        guard let data = try keychain.get(account: Self.accountTokensAccount) else { return [:] }
        return try JSONDecoder().decode([String: Tokens].self, from: data)
    }

    var hasSecret: Bool {
        ((try? keychain.getString(account: Self.secretAccount)) ?? nil)?.isEmpty == false
    }

    func disconnectAccount() throws {
        try Self.keychainLock.withLock {
            try keychain.delete(account: Self.accountTokensAccount)
            try keychain.delete(account: Self.tokensAccount)
            try keychain.delete(account: Self.secretAccount)
        }
    }

    func authenticate(
        rpc: RPCClient, identity: DiscordIdentity, clientID: String, log: @Sendable (String) -> Void
    ) async throws -> String {
        try await authenticate(
            key: AccountTokenKey(applicationID: clientID, userID: identity.id),
            authorize: {
                let auth: AuthorizeData = try await rpc.request(
                    "AUTHORIZE", args: AuthorizeArgs(clientId: clientID, scopes: Self.scopes),
                    as: AuthorizeData.self, timeout: .seconds(180))
                return auth.code
            },
            verify: { tokens in
                let data: AuthenticateData = try await rpc.request(
                    "AUTHENTICATE", args: AuthenticateArgs(accessToken: tokens.accessToken), as: AuthenticateData.self)
                return data.user
            },
            exchange: { try await exchange(form: $0, clientID: clientID) },
            lookupLegacyOwner: { try await lookupLegacyOwner($0) },
            log: log)
    }

    /// The transports are injectable so account switching can be tested without a running Discord.
    func authenticate(
        key: AccountTokenKey,
        authorize: () async throws -> String,
        verify: (Tokens) async throws -> DiscordIdentity?,
        exchange: ([String: String]) async throws -> Tokens,
        lookupLegacyOwner: (Tokens) async throws -> AccountTokenKey?,
        log: @Sendable (String) -> Void = { _ in }
    ) async throws -> String {
        try Task.checkCancellation()
        var stored = try loadTokens(for: key)
        if stored == nil {
            stored = try await migrateLegacy(for: key, exchange: exchange, lookupOwner: lookupLegacyOwner)
        }

        if let original = stored {
            do {
                if !original.needsRefresh {
                    do {
                        return try await authenticatedUsername(original, key: key, verify: verify)
                    } catch RPCError.server(let code, let message) where Self.isRejectedAccessToken(code, message) {
                        // An access token can be invalid before its nominal expiry. Refresh once.
                    }
                }
                log("Refreshing this account’s access token")
                let tokens = try await exchange(["grant_type": "refresh_token", "refresh_token": original.refreshToken])
                // Save the rotated grant before RPC, even if the socket drops immediately.
                try saveTokens(tokens, for: key)
                return try await authenticatedUsername(tokens, key: key, verify: verify)
            } catch let error as AuthError where error.isInvalidGrant {
                log("This account’s grant is no longer valid")
            } catch RPCError.server(let code, let message) where Self.isRejectedAccessToken(code, message) {
                // Transport, rate-limit and unrelated RPC errors must not open a consent dialog.
                log("Discord rejected this account’s access token")
            }
        }

        try Task.checkCancellation()
        log("Waiting for authorization in Discord…")
        let code = try await authorize()
        try Task.checkCancellation()
        let tokens = try await exchange([
            "grant_type": "authorization_code", "code": code, "redirect_uri": Self.redirectURI,
        ])
        let name = try await authenticatedUsername(tokens, key: key, verify: verify)
        try saveTokens(tokens, for: key)
        return name
    }

    private func authenticatedUsername(
        _ tokens: Tokens, key: AccountTokenKey, verify: (Tokens) async throws -> DiscordIdentity?
    ) async throws -> String {
        try Task.checkCancellation()
        let user = try await verify(tokens)
        try Task.checkCancellation()
        guard user?.id == key.userID else { throw AuthError.accountChanged }
        return user?.username ?? "unknown"
    }

    private static func isRejectedAccessToken(_ code: Int?, _ message: String) -> Bool {
        let message = message.lowercased()
        return code == 4009 || message.contains("invalid token") || message.contains("invalid access token")
            || message.contains("invalid oauth2 access token") || message.contains("token is expired")
    }

    private func migrateLegacy(
        for key: AccountTokenKey,
        exchange: ([String: String]) async throws -> Tokens,
        lookupOwner: (Tokens) async throws -> AccountTokenKey?
    ) async throws -> Tokens? {
        guard let data = try keychain.get(account: Self.tokensAccount),
              var legacy = try? JSONDecoder().decode(Tokens.self, from: data) else { return nil }

        if legacy.needsRefresh {
            do {
                legacy = try await exchange(["grant_type": "refresh_token", "refresh_token": legacy.refreshToken])
            } catch let error as AuthError where error.isInvalidGrant {
                // The old record may belong to another application. Don't overwrite it with a new grant.
                return nil
            }
            try Self.keychainLock.withLock {
                try Task.checkCancellation()
                if try keychain.get(account: Self.tokensAccount) == data {
                    try keychain.set(JSONEncoder().encode(legacy), account: Self.tokensAccount)
                }
            }
        }

        guard let owner = try await lookupOwner(legacy) else { return nil }
        // Never apply an unlabelled token to the active IPC account before verifying its owner.
        return try Self.keychainLock.withLock {
            try Task.checkCancellation()
            guard let current = try keychain.get(account: Self.tokensAccount),
                  current == data || (try? JSONDecoder().decode(Tokens.self, from: current)) == legacy else {
                return try readAccountTokens()[key.storageKey]
            }
            var entries = try readAccountTokens()
            if entries[owner.storageKey] == nil {
                entries[owner.storageKey] = legacy
                try keychain.set(JSONEncoder().encode(entries), account: Self.accountTokensAccount)
            }
            try keychain.delete(account: Self.tokensAccount)
            return entries[key.storageKey]
        }
    }

    private struct TokenResponse: Decodable {
        let accessToken: String
        let refreshToken: String
        let expiresIn: Double
    }

    private struct AuthorizationInfo: Decodable {
        struct ID: Decodable { let id: String }
        let application: ID
        let user: ID?
    }

    private struct OAuthFailure: Decodable { let error: String }

    private func lookupLegacyOwner(_ tokens: Tokens) async throws -> AccountTokenKey? {
        var request = URLRequest(url: URL(string: "https://discord.com/api/v10/oauth2/@me")!)
        request.setValue("Bearer \(tokens.accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { return nil }
        guard status == 200 else { throw AuthError.token(status, "authorization lookup failed") }
        let result = try JSONDecoder().decode(AuthorizationInfo.self, from: data)
        guard let userID = result.user?.id, Credentials.isValidClientID(userID),
              Credentials.isValidClientID(result.application.id) else { return nil }
        return AccountTokenKey(applicationID: result.application.id, userID: userID)
    }

    private func exchange(form: [String: String], clientID: String) async throws -> Tokens {
        guard let secret = try keychain.getString(account: Self.secretAccount), !secret.isEmpty else {
            throw AuthError.missingSecret
        }
        var body = form
        body["client_id"] = clientID
        body["client_secret"] = secret
        var comps = URLComponents()
        comps.queryItems = body.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: URL(string: "https://discord.com/api/oauth2/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data((comps.percentEncodedQuery ?? "").utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            // Whitelist the few actionable error codes; do not log arbitrary response bodies.
            let code = (try? JSONDecoder().decode(OAuthFailure.self, from: data))?.error
            throw AuthError.token(status, ["invalid_grant", "invalid_client", "invalid_scope"].contains(code ?? "")
                ? code ?? "request failed" : "request failed")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let result = try decoder.decode(TokenResponse.self, from: data)
        return Tokens(accessToken: result.accessToken, refreshToken: result.refreshToken,
                      expiresAt: Date().addingTimeInterval(result.expiresIn))
    }
}
