import Foundation

enum AuthError: Error, LocalizedError {
    case missingSecret
    case token(Int, String)
    var errorDescription: String? {
        switch self {
        case .missingSecret: "No client secret saved"
        case .token(let status, let msg): "Token endpoint returned \(status): \(msg)"
        }
    }
}

enum Credentials {
    /// Discord snowflake: digits only, 17-20 long.
    static func isValidClientID(_ s: String) -> Bool {
        (17...20).contains(s.count) && s.allSatisfy(\.isASCII) && s.allSatisfy(\.isNumber)
    }
}

struct Tokens: Codable, Equatable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
}

/// OAuth flow for the local RPC: AUTHORIZE -> token exchange -> AUTHENTICATE, with refresh.
struct AuthManager: Sendable {
    static let scopes = ["rpc", "identify", "rpc.voice.read", "rpc.voice.write", "rpc.notifications.read"]
    static let redirectURI = "http://localhost"
    static let secretAccount = "clientSecret"
    static let tokensAccount = "tokens"

    var keychain = KeychainStore()

    func loadTokens() -> Tokens? {
        guard let data = try? keychain.get(account: Self.tokensAccount) else { return nil }
        return try? JSONDecoder().decode(Tokens.self, from: data)
    }

    var hasSecret: Bool {
        ((try? keychain.getString(account: Self.secretAccount)) ?? nil)?.isEmpty == false
    }

    func disconnectAccount() throws {
        try keychain.delete(account: Self.tokensAccount)
        try keychain.delete(account: Self.secretAccount)
    }

    /// Returns the authenticated username. `log` receives non-secret progress lines.
    func authenticate(rpc: RPCClient, clientID: String, log: @Sendable (String) -> Void) async throws -> String {
        let clock = ContinuousClock()
        let start = clock.now
        let stored = loadTokens()
        log("keychain read took \(start.duration(to: clock.now))")
        if var tokens = stored {
            if tokens.expiresAt < Date().addingTimeInterval(60) {
                log("Access token expired, refreshing")
                tokens = try await refresh(tokens, clientID: clientID)
            }
            do {
                let t = clock.now
                defer { log("AUTHENTICATE took \(t.duration(to: clock.now))") }
                return try await rpcAuthenticate(rpc, tokens.accessToken)
            } catch RPCError.server(let code, let message) {
                log("Stored token rejected (\(code.map(String.init) ?? "?"): \(message)), re-authorizing")
            }
        }
        log("Waiting for the authorization dialog in Discord…")
        let auth: AuthorizeData = try await rpc.request(
            "AUTHORIZE", args: AuthorizeArgs(clientId: clientID, scopes: Self.scopes),
            as: AuthorizeData.self, timeout: .seconds(180))
        let tokens = try await exchange(form: [
            "grant_type": "authorization_code", "code": auth.code, "redirect_uri": Self.redirectURI,
        ], clientID: clientID)
        return try await rpcAuthenticate(rpc, tokens.accessToken)
    }

    private func rpcAuthenticate(_ rpc: RPCClient, _ token: String) async throws -> String {
        let data: AuthenticateData = try await rpc.request(
            "AUTHENTICATE", args: AuthenticateArgs(accessToken: token), as: AuthenticateData.self)
        return data.user?.username ?? "unknown"
    }

    private func refresh(_ tokens: Tokens, clientID: String) async throws -> Tokens {
        try await exchange(form: ["grant_type": "refresh_token", "refresh_token": tokens.refreshToken], clientID: clientID)
    }

    private struct TokenResponse: Decodable {
        let accessToken: String; let refreshToken: String; let expiresIn: Double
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
        guard let url = URL(string: "https://discord.com/api/oauth2/token") else { throw AuthError.token(0, "bad URL") }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data((comps.percentEncodedQuery ?? "").utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            // Server error text only (e.g. invalid_grant); it never echoes our secret.
            throw AuthError.token(status, String(data: data, encoding: .utf8)?.prefix(200).description ?? "")
        }
        let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase
        let r = try d.decode(TokenResponse.self, from: data)
        let tokens = Tokens(accessToken: r.accessToken, refreshToken: r.refreshToken,
                            expiresAt: Date().addingTimeInterval(r.expiresIn))
        try keychain.set(JSONEncoder().encode(tokens), account: Self.tokensAccount)
        return tokens
    }
}
