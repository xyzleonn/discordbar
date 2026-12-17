import SwiftUI

struct VoiceMenuView: View {
    @Environment(AppState.self) private var state
    let channel: String
    let muted: Bool
    let deafened: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(channel).font(.headline).lineLimit(1)
                if let start = state.callStartedAt {
                    Text(start, style: .timer)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Call duration")
                }
            }
            .padding(.horizontal, 8)

            Divider()

            VStack(spacing: 0) {
                MenuRow(title: muted ? "Unmute" : "Mute",
                        systemImage: muted ? "mic.fill" : "mic.slash.fill") {
                    Task { await state.toggleMute() }
                }
                MenuRow(title: deafened ? "Undeafen" : "Deafen",
                        systemImage: deafened ? "headphones" : "headphones.slash") {
                    Task { await state.toggleDeafen() }
                }
            }

            if let error = state.actionError {
                Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal, 8)
            }

            Divider()

            DisclosureGroup("Pings (\(state.pings.items.count))") {
                PingListView(limit: 5)
            }
            .padding(.horizontal, 8)

            Divider()

            MenuRow(title: "Quit Call", systemImage: "phone.down.fill", destructive: true) {
                Task { await state.leaveCall() }
            }
            MenuRow(title: "Settings", systemImage: "gearshape") { state.showSettings = true }
            MenuRow(title: "Quit App", systemImage: "power") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(8)
        .frame(width: 280, alignment: .leading)
    }
}
