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
                if !player.setSongs.isEmpty {
                    SetSongs()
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

/// The songs inside the SoundCloud set, profile or likes that plays; a tap plays one.
private struct SetSongs: View {
    @Environment(Player.self) private var player

    var body: some View {
        Section(player.track?.kind == "set" ? "In this set" : "In this list") {
            ForEach(Array(player.setSongs.enumerated()), id: \.offset) { i, song in
                let current = i == player.setSongIndex
                Button { player.playSong(at: i) } label: {
                    HStack(spacing: 12) {
                        Artwork(address: song.cover, source: .soundcloud, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title.isEmpty ? String(localized: "Song \(i + 1)") : song.title)
                                .lineLimit(1)
                                .foregroundStyle(.accent(when: current, else: .primary))
                            if !song.artist.isEmpty {
                                Text(song.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 4)
                        if song.duration > 0 {
                            Text(Format.time(song.duration)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current ? .isSelected : [])
            }
        }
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
