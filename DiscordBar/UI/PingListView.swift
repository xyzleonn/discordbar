import SwiftUI

struct PingListView: View {
    @Environment(AppState.self) private var state
    var limit = 10

    var body: some View {
        let items = Array(state.pings.items.prefix(limit))
        if items.isEmpty {
            Text("No pings yet. Discord provides no history from before DiscordBar started.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(items) { ping in
                    PingRow(ping: ping, showPreview: state.showPingPreviews)
                }
            }
        }
    }
}

private struct PingRow: View {
    let ping: Ping
    let showPreview: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(ping.title).font(.callout.weight(.medium)).lineLimit(1)
                Spacer(minLength: 8)
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    Text(ping.receivedAt.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if showPreview, !ping.body.isEmpty {
                Text(ping.body).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
