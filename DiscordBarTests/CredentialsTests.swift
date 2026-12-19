import Testing
import Foundation
@testable import DiscordBar

struct CredentialsTests {
    @Test func clientIDValidation() {
        #expect(Credentials.isValidClientID("123456789012345678"))
        #expect(!Credentials.isValidClientID(""))
        #expect(!Credentials.isValidClientID("12345"))
        #expect(!Credentials.isValidClientID("158319066594318755x"))
        #expect(!Credentials.isValidClientID("123456789012345678901"))
    }

    @Test func keychainRoundTripAndDelete() throws {
        let store = KeychainStore(service: "com.leon.DiscordBar.tests.\(UUID().uuidString)")
        #expect(try store.getString(account: "a") == nil)
        try store.setString("one", account: "a")
        try store.setString("two", account: "a") // update path
        #expect(try store.getString(account: "a") == "two")
        try store.delete(account: "a")
        #expect(try store.getString(account: "a") == nil)
        try store.delete(account: "a") // deleting a missing item is fine
    }
}

struct AccountAuthorizationTests {
    private let appID = "123456789012345678"
    private let userA = "123456789012345679"
    private let userB = "123456789012345680"

    private func manager() -> AuthManager {
        AuthManager(keychain: KeychainStore(service: "com.leon.DiscordBar.tests.\(UUID().uuidString)"))
    }

    private func tokens(_ name: String, expiresIn: TimeInterval = 3600) -> Tokens {
        Tokens(accessToken: "fixture-\(name)", refreshToken: "refresh-fixture-\(name)",
               expiresAt: Date().addingTimeInterval(expiresIn))
    }

    @Test func switchingBackReusesEachAccountsGrant() async throws {
        let auth = manager()
        defer { try? auth.disconnectAccount() }
        var prompts = [String]()

        func signIn(_ userID: String) async throws -> String {
            try await auth.authenticate(key: AccountTokenKey(applicationID: appID, userID: userID),
                authorize: { prompts.append(userID); return userID },
                verify: {
                    #expect($0.accessToken == "fixture-\(userID)")
                    return DiscordIdentity(id: userID, username: userID)
                },
                exchange: {
                    #expect($0["grant_type"] == "authorization_code")
                    return tokens(try #require($0["code"]))
                },
                lookupLegacyOwner: { _ in nil })
        }

        #expect(try await signIn(userA) == userA)
        #expect(try await signIn(userB) == userB)
        #expect(try await signIn(userA) == userA)
        #expect(try await signIn(userB) == userB)
        #expect(prompts == [userA, userB])
        #expect(try auth.loadTokens(for: AccountTokenKey(applicationID: userB, userID: userA)) == nil)
        try auth.disconnectAccount()
        let keyA = AccountTokenKey(applicationID: appID, userID: userA)
        let keyB = AccountTokenKey(applicationID: appID, userID: userB)
        #expect(try auth.loadTokens(for: keyA) == nil)
        #expect(try auth.loadTokens(for: keyB) == nil)
    }

    @Test func legacyGrantIsMigratedForItsOwnerNotTheActiveAccount() async throws {
        let auth = manager()
        defer { try? auth.disconnectAccount() }
        let legacy = tokens("legacy-A")
        try auth.keychain.set(JSONEncoder().encode(legacy), account: AuthManager.tokensAccount)
        let keyA = AccountTokenKey(applicationID: appID, userID: userA)

        let name = try await auth.authenticate(key: AccountTokenKey(applicationID: appID, userID: userB),
            authorize: { "new-B" },
            verify: {
                #expect($0.accessToken == "fixture-new-B")
                return DiscordIdentity(id: userB, username: "B")
            },
            exchange: { _ in tokens("new-B") },
            lookupLegacyOwner: {
                #expect($0 == legacy)
                return keyA
            })

        #expect(name == "B")
        #expect(try auth.loadTokens(for: keyA) == legacy)
        #expect(try auth.keychain.get(account: AuthManager.tokensAccount) == nil)
    }

    @Test func revokedRefreshPromptsAndOnlyReplacesThatAccountsGrant() async throws {
        let auth = manager()
        defer { try? auth.disconnectAccount() }
        let keyA = AccountTokenKey(applicationID: appID, userID: userA)
        let keyB = AccountTokenKey(applicationID: appID, userID: userB)
        let other = tokens("B")
        try auth.saveTokens(tokens("expired", expiresIn: -120), for: keyA)
        try auth.saveTokens(other, for: keyB)
        let name = try await auth.authenticate(key: keyA, authorize: { "new-A" },
            verify: { _ in DiscordIdentity(id: userA, username: "A") },
            exchange: {
                if $0["grant_type"] == "refresh_token" { throw AuthError.token(400, "invalid_grant") }
                return tokens("new-A")
            },
            lookupLegacyOwner: { _ in nil })
        #expect(name == "A")
        #expect(try auth.loadTokens(for: keyA)?.accessToken == "fixture-new-A")
        #expect(try auth.loadTokens(for: keyB) == other)
    }

    @Test func wrongAccountIsNotAcceptedOrSaved() async throws {
        let auth = manager()
        defer { try? auth.disconnectAccount() }
        let key = AccountTokenKey(applicationID: appID, userID: userA)
        do {
            _ = try await auth.authenticate(key: key, authorize: { "new-A" },
                verify: { _ in DiscordIdentity(id: userB, username: "B") },
                exchange: { _ in tokens("new-A") }, lookupLegacyOwner: { _ in nil })
            Issue.record("Mismatched account must not authenticate")
        } catch AuthError.accountChanged {}
        #expect(try auth.loadTokens(for: key) == nil)
    }

    @Test func transientRPCErrorDoesNotOpenConsent() async throws {
        let auth = manager()
        defer { try? auth.disconnectAccount() }
        let key = AccountTokenKey(applicationID: appID, userID: userA)
        let saved = tokens("saved")
        try auth.saveTokens(saved, for: key)
        do {
            _ = try await auth.authenticate(key: key,
                authorize: { Issue.record("Unexpected consent prompt"); return "unused" },
                verify: { _ in throw RPCError.timeout },
                exchange: { _ in Issue.record("Unexpected token exchange"); return tokens("unused") },
                lookupLegacyOwner: { _ in nil })
            Issue.record("Timeout must be propagated")
        } catch RPCError.timeout {}
        #expect(try auth.loadTokens(for: key) == saved)
    }
}
