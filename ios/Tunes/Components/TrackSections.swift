import SwiftUI
import TunesKit

/// Play and Shuffle for a whole list, as the first row of a screen.
struct PlayAllRow: View {
    let tracks: [Track]
    let context: String

    @Environment(Player.self) private var player
    @Environment(Appearance.self) private var appearance

    var body: some View {
        HStack(spacing: 12) {
            Button {
                player.play(tracks, shuffle: false, context: PlayContext(label: context))
            } label: {
                Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(appearance.ink)
            Button {
                player.playShuffled(tracks, context: PlayContext(label: context))
            } label: {
                Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .controlSize(.large)
        .disabled(tracks.isEmpty)
        .listRowSeparator(.hidden)
    }
}

/// A screen with one list of tracks (favorites, a smart playlist, "Show all").
struct TrackListScreen: View {
    let title: String
    let tracks: [Track]
    var empty: LocalizedStringKey = "Nothing here yet."

    var body: some View {
        List {
            Group {
                if tracks.isEmpty {
                    ContentUnavailableView(empty, systemImage: "music.note.list")
                        .listRowSeparator(.hidden)
                } else {
                    PlayAllRow(tracks: tracks, context: title)
                    ForEach(tracks) { TrackRow(track: $0, list: tracks, context: title) }
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .navigationTitle(title)
        .toolbar {
            if !tracks.isEmpty {
                Menu("More", systemImage: "ellipsis") {
                    DownloadAllButton(tracks: tracks)
                    AddToPlaylistMenu(tracks: tracks.filter { !$0.isLive })
                }
            }
        }
    }
}
