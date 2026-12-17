import Testing
import Foundation
@testable import DiscordBar

struct PingStoreTests {
    private func ping(_ id: String) -> Ping { Ping(id: id, title: "t", body: "b", receivedAt: Date()) }

    @Test func newestFirst() {
        var s = PingStore()
        s.add(ping("1")); s.add(ping("2"))
        #expect(s.items.map(\.id) == ["2", "1"])
    }

    @Test func deduplicatesById() {
        var s = PingStore()
        let first = s.add(ping("1"))
        let second = s.add(ping("1"))
        #expect(first)
        #expect(!second)
        #expect(s.items.count == 1)
    }

    @Test func capsAtFiftyDroppingOldest() {
        var s = PingStore()
        for i in 0..<60 { s.add(ping("\(i)")) }
        #expect(s.items.count == 50)
        #expect(s.items.first?.id == "59")
        #expect(s.items.last?.id == "10")
    }

    @Test func clearEmpties() {
        var s = PingStore(); s.add(ping("1")); s.clear()
        #expect(s.items.isEmpty)
    }

    @Test func buildsPingFromNotificationFixture() throws {
        let json = #"{"cmd":"DISPATCH","evt":"NOTIFICATION_CREATE","data":{"channel_id":"1","message":{"id":"m1","content":"x","author":{"id":"2","username":"test user 2"}},"icon_url":"u","title":"test_user (#general)","body":"test message"}}"#
        let n = try #require(try RPCCoding.decoder.decode(RPCMessage<NotificationData>.self, from: Data(json.utf8)).data)
        let p = try #require(Ping(n))
        #expect(p.id == "m1" && p.title == "test_user (#general)" && p.body == "test message")
    }

    @Test func emptyNotificationIsIgnoredAndMissingIdFallsBack() throws {
        let empty = try RPCCoding.decoder.decode(NotificationData.self, from: Data("{}".utf8))
        #expect(Ping(empty) == nil)
        let noId = try RPCCoding.decoder.decode(NotificationData.self, from: Data(#"{"channel_id":"5","title":"a","body":"b"}"#.utf8))
        #expect(Ping(noId)?.id == "5|a|b")
    }
}
