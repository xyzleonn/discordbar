import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var state
    @State private var confirmDisconnect = false

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { state.showSettings = false } label: { Label("Back", systemImage: "chevron.left") }
                    .buttonStyle(.plain)
                Spacer()
                Text("Settings").font(.headline)
                Spacer()
            }
            .padding(.horizontal, 8)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Launch at login", isOn: Binding(
                    get: { state.launchAtLogin }, set: { state.setLaunchAtLogin($0) }))
                if let error = state.launchAtLoginError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                Toggle("Show ping previews", isOn: $state.showPingPreviews)
            }
            .padding(.horizontal, 8)

            Divider()

            if confirmDisconnect {
                Text("This removes the client secret and every saved Discord authorization from your Keychain.")
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
                    .fixedSize(horizontal: false, vertical: true)
                MenuRow(title: "Reset Discord Setup", systemImage: "person.crop.circle.badge.xmark", destructive: true) {
                    Task { await state.disconnectAccount() }
                }
                MenuRow(title: "Cancel", systemImage: "xmark") { confirmDisconnect = false }
            } else {
                MenuRow(title: "Reset Discord Setup…", systemImage: "person.crop.circle.badge.xmark", destructive: true) {
                    confirmDisconnect = true
                }
            }
        }
        .padding(8)
        .frame(width: 280, alignment: .leading)
    }
}
