import SwiftUI

struct IdleMenuView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pings").font(.headline).padding(.horizontal, 8)
            PingListView()
            Divider()
            if !state.pings.items.isEmpty {
                MenuRow(title: "Clear", systemImage: "trash") { state.clearPings() }
            }
            MenuRow(title: "Open Discord", systemImage: "arrow.up.forward.app") { state.openDiscord() }
            MenuRow(title: "Settings", systemImage: "gearshape") { state.showSettings = true }
            MenuRow(title: "Quit App", systemImage: "power") { NSApplication.shared.terminate(nil) }
        }
        .padding(8)
        .frame(width: 280, alignment: .leading)
    }
}
