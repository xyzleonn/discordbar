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
