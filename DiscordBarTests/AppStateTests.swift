import Testing
@testable import DiscordBar

@MainActor
struct AppStateTests {
    @Test func startsNotConfigured() {
        #expect(AppState().connection == .notConfigured)
    }
}
