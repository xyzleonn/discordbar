import SwiftUI

@main
struct DiscordBarApp: App {
    @State private var state = AppState()

    var body: some Scene {
        MenuBarExtra("DiscordBar", systemImage: "bubble.left.fill") {
            SpikeView().environment(state)
        }
        .menuBarExtraStyle(.window)
    }
}
