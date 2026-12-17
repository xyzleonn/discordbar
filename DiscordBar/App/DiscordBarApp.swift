import SwiftUI

@main
struct DiscordBarApp: App {
    @State private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            RootMenuView().environment(state)
        } label: {
            MenuBarIcon(state: state.connection)
                .task { await state.startIfConfigured() }
        }
        .menuBarExtraStyle(.window)
    }
}
