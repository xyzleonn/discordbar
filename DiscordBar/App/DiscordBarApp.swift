import SwiftUI

@main
struct DiscordBarApp: App {
    @State private var state = AppState()

    var body: some Scene {
        MenuBarExtra("DiscordBar", systemImage: "bubble.left.fill") {
            VStack(alignment: .leading, spacing: 8) {
                Text("DiscordBar")
                    .font(.headline)
                Text("Phase 0: empty menu bar app")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Divider()
                Button("Quit App") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .padding(12)
            .frame(width: 280, alignment: .leading)
            .environment(state)
        }
        .menuBarExtraStyle(.window)
    }
}
