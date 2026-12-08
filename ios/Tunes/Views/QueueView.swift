import SwiftUI
import TunesKit

/// What plays now and next: reorder, remove, jump.
struct QueueView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let track = player.track {
                    Section("Now playing") {
                        QueueRow(track: track, current: true)
                    }
                }
                Section {
                    // Rows count from the song after the current one; the queue from its start.
                    let base = player.index + 1
                    ForEach(Array(player.upNext.enumerated()), id: \.offset) { offset, track in
                        QueueRow(track: track, current: false)
                            .contentShape(.rect)
                            .onTapGesture { player.jump(to: base + offset) }
                    }
                    .onMove { rows, to in player.move(from: IndexSet(rows.map { $0 + base }), to: to + base) }
                    .onDelete { rows in player.remove(at: IndexSet(rows.map { $0 + base })) }
                } header: {
                    HStack {
                        Text("Up next")
                        Spacer()
                        if !player.upNext.isEmpty {
                            Button("Clear") { player.clearUpNext() }
                                .font(.subheadline)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Queue")
            .inlineTitle()
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                #endif
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark", role: .confirm) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct QueueRow: View {
    let track: Track
    let current: Bool

    var body: some View {
        HStack(spacing: 12) {
            Artwork(address: track.cover, source: track.sourceKind, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).lineLimit(1).foregroundStyle(.accent(when: current, else: .primary))
                Text(Format.subtitle(track)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}
