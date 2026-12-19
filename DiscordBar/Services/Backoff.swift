import Foundation

/// Exponential backoff: 1, 2, 4, 8, 16, then capped. Never returns less than the base.
struct Backoff: Equatable {
    var base: TimeInterval = 1
    var cap: TimeInterval = 30
    private var attempt = 0

    mutating func next() -> TimeInterval {
        let delay = min(cap, base * pow(2, Double(attempt)))
        attempt += 1
        return delay
    }

    mutating func reset() { attempt = 0 }
}

/// Decides whether a failed connection attempt is worth retrying.
enum RetryPolicy {
    enum Decision: Equatable {
        case retry(SessionModel.Phase)
        case fatal(SessionModel.Phase)
    }

    static func decide(_ error: Error) -> Decision {
        switch error {
        case SocketError.noSocketFound:
            return .retry(.discordNotRunning)
        case AuthError.missingSecret:
            return .fatal(.notConfigured)
        case AuthError.token(let status, _) where (400..<500).contains(status) && status != 429:
            // Bad secret, revoked grant: retrying cannot help.
            return .fatal(.error(error.localizedDescription))
        case RPCError.closed(let code, _) where code != nil:
            // Discord rejected the handshake (e.g. invalid client id).
            return .fatal(.error(error.localizedDescription))
        default:
            return .retry(.error(error.localizedDescription))
        }
    }
}
