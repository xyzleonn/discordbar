import Testing
import Foundation
@testable import DiscordBar

struct BackoffTests {
    @Test func doublesThenCaps() {
        var b = Backoff()
        #expect([b.next(), b.next(), b.next(), b.next(), b.next(), b.next(), b.next()] == [1, 2, 4, 8, 16, 30, 30])
    }

    @Test func resetStartsOver() {
        var b = Backoff()
        _ = b.next(); _ = b.next()
        b.reset()
        #expect(b.next() == 1)
    }

    @Test func neverBelowBase() {
        var b = Backoff()
        for _ in 0..<100 { #expect(b.next() >= 1) }
    }
}

struct RetryPolicyTests {
    @Test func discordClosedRetriesAsNotRunning() {
        #expect(RetryPolicy.decide(SocketError.noSocketFound) == .retry(.discordNotRunning))
    }

    @Test func missingSecretIsFatalAndNotConfigured() {
        #expect(RetryPolicy.decide(AuthError.missingSecret) == .fatal(.notConfigured))
    }

    @Test func badCredentialsAreFatalButServerErrorsRetry() {
        if case .fatal = RetryPolicy.decide(AuthError.token(401, "x")) {} else { Issue.record("401 should be fatal") }
        if case .retry = RetryPolicy.decide(AuthError.token(503, "x")) {} else { Issue.record("503 should retry") }
    }

    @Test func handshakeRejectionIsFatalButPlainEOFRetries() {
        if case .fatal = RetryPolicy.decide(RPCError.closed(code: 4000, message: "Invalid Client ID")) {} else { Issue.record() }
        if case .retry = RetryPolicy.decide(RPCError.closed(code: nil, message: nil)) {} else { Issue.record() }
    }

    @Test func timeoutsAndNetworkErrorsRetry() {
        if case .retry = RetryPolicy.decide(RPCError.timeout) {} else { Issue.record() }
        if case .retry = RetryPolicy.decide(URLError(.notConnectedToInternet)) {} else { Issue.record() }
    }
}
