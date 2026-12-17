import Foundation

struct Ping: Identifiable, Equatable, Sendable {
    let id: String
    /// Discord's own notification title, e.g. "sender (#channel)" or just the DM sender.
    let title: String
    let body: String
    let receivedAt: Date

    init(id: String, title: String, body: String, receivedAt: Date) {
        self.id = id; self.title = title; self.body = body; self.receivedAt = receivedAt
    }

    /// Returns nil when the notification carries nothing worth showing.
    init?(_ n: NotificationData, now: Date = Date()) {
        let sender = n.message?.author?.globalName ?? n.message?.author?.username
        let title = n.title ?? sender ?? ""
        let body = n.body ?? ""
        guard !title.isEmpty || !body.isEmpty else { return nil }
        self.init(id: n.message?.id ?? "\(n.channelId ?? "")|\(title)|\(body)",
                  title: title.isEmpty ? "Discord" : title, body: body, receivedAt: now)
    }
}

/// In-memory only (no message content is persisted). Newest first, deduplicated, capped.
struct PingStore: Equatable {
    static let capacity = 50
    private(set) var items: [Ping] = []

    /// Returns false when the ping was a duplicate.
    @discardableResult
    mutating func add(_ ping: Ping) -> Bool {
        guard !items.contains(where: { $0.id == ping.id }) else { return false }
        items.insert(ping, at: 0)
        if items.count > Self.capacity { items.removeLast(items.count - Self.capacity) }
        return true
    }

    mutating func clear() { items.removeAll() }
}
