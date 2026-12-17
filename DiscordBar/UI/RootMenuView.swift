import SwiftUI

/// Picks the menu content for the current state.
struct RootMenuView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        switch state.connection {
        case .inVoice(let channel, let muted, let deafened):
            VoiceMenuView(channel: channel, muted: muted, deafened: deafened)
        case .idle:
            IdleMenuView()
        default:
            SpikeView() // replaced by IdleMenuView / SetupView in phases 4-5
        }
    }
}
