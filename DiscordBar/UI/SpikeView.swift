import SwiftUI

/// Temporary phase 1 panel to verify socket, auth and GET_VOICE_SETTINGS.
struct SpikeView: View {
    @Environment(AppState.self) private var state
    @State private var secret = ""

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 8) {
            Text("DiscordBar – Spike").font(.headline)
            TextField("Client ID", text: $state.clientID).textFieldStyle(.roundedBorder)
            HStack {
                SecureField("Client Secret", text: $secret).textFieldStyle(.roundedBorder)
                Button("Save") { state.saveSecret(secret); secret = "" }
                    .disabled(secret.isEmpty)
            }
            Button("Run spike") { Task { await state.runSpike() } }
                .disabled(state.spikeRunning)
            ForEach(Array(state.spikeLog.enumerated()), id: \.offset) { _, line in
                Text(line).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Divider()
            Button("Quit App") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 280, alignment: .leading)
    }
}
