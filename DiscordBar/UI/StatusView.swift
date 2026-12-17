import SwiftUI

/// Shown while connecting, when Discord is closed, or after an error.
struct StatusView: View {
    @Environment(AppState.self) private var state
    let connection: ConnectionState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch connection {
            case .authorizing:
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Connecting to Discord…") }
                Text("If Discord asks for permission, approve it there.")
                    .font(.callout).foregroundStyle(.secondary)
            case .discordNotRunning:
                Text("Discord isn't running").font(.headline)
                Text("Start Discord and DiscordBar connects.").font(.callout).foregroundStyle(.secondary)
                MenuRow(title: "Open Discord", systemImage: "arrow.up.forward.app") { state.openDiscord() }
                MenuRow(title: "Retry", systemImage: "arrow.clockwise") { Task { await state.start() } }
            case .error(let message):
                Text("Something went wrong").font(.headline)
                Text(message).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                MenuRow(title: "Retry", systemImage: "arrow.clockwise") { Task { await state.start() } }
                MenuRow(title: "Edit Credentials", systemImage: "key") { state.editCredentials() }
            default:
                EmptyView()
            }
            Divider()
            MenuRow(title: "Quit App", systemImage: "power") { NSApplication.shared.terminate(nil) }
        }
        .padding(8)
        .frame(width: 280, alignment: .leading)
    }
}
