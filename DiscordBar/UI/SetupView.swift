import SwiftUI
import AppKit

struct SetupView: View {
    @Environment(AppState.self) private var state
    @State private var clientID = ""
    @State private var secret = ""
    @State private var hasSavedSecret = false
    private let redirectURI = AuthManager.redirectURI
    private let portalURL = URL(string: "https://discord.com/developers/applications")

    private var canSubmit: Bool {
        Credentials.isValidClientID(clientID.trimmingCharacters(in: .whitespaces))
            && (hasSavedSecret || !secret.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Set up DiscordBar").font(.headline)
            Text("DiscordBar talks to your local Discord app through your own Developer App. Nothing leaves your Mac except Discord's login endpoints.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                step(1, "Create a New Application in the Developer Portal.")
                if let portalURL { Link("Open Developer Portal", destination: portalURL).font(.callout).padding(.leading, 24) }
                step(2, "OAuth2 → Redirects: add this URI and save.")
                HStack {
                    Text(redirectURI).font(.callout.monospaced()).textSelection(.enabled)
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(redirectURI, forType: .string)
                    }
                }.padding(.leading, 24)
                step(3, "General Information: copy the Application ID. OAuth2: Reset Secret and copy it.")
                step(4, "Paste both below. Use the account that owns the app.")
            }
            .padding(.vertical, 4)

            TextField("Client ID", text: $clientID).textFieldStyle(.roundedBorder)
            SecureField(hasSavedSecret ? "Client Secret (saved, leave empty to keep)" : "Client Secret", text: $secret).textFieldStyle(.roundedBorder)
            Button("Connect") {
                let id = clientID, s = secret
                secret = ""
                Task { await state.completeSetup(clientID: id, secret: s) }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canSubmit)

            Text("The secret is stored in your macOS Keychain only.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            MenuRow(title: "Quit App", systemImage: "power") { NSApplication.shared.terminate(nil) }
        }
        .padding(12)
        .frame(width: 320, alignment: .leading)
        .onAppear { clientID = state.clientID; hasSavedSecret = state.hasSavedSecret }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n)").font(.callout.weight(.semibold)).frame(width: 16)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}
