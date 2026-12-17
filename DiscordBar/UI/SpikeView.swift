import SwiftUI

/// Temporary panel (phases 1-2): setup inputs plus a live state readout.
struct SpikeView: View {
    @Environment(AppState.self) private var state
    @State private var secret = ""

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 8) {
            Text("DiscordBar – Spike").font(.headline)
            Text(String(describing: state.connection)).font(.caption.monospaced())
            TextField("Client ID", text: $state.clientID).textFieldStyle(.roundedBorder)
            HStack {
                SecureField("Client Secret", text: $secret).textFieldStyle(.roundedBorder)
                Button("Save") { state.saveSecret(secret); secret = "" }
                    .disabled(secret.isEmpty)
            }
            Button("Connect") { Task { await state.start() } }
                .disabled(state.isConnecting)
            ForEach(Array(state.log.enumerated()), id: \.offset) { _, line in
                Text(line).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Divider()
            Button("Quit App") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 280, alignment: .leading)
    }
}
