import SwiftUI
import TunesKit

/// An Audius artist: picture, followers, bio and their tracks.
struct ArtistView: View {
    let id: String
    @State private var sort = Audius.ArtistSort.plays
    @State private var state: Loadable<(artist: AudiusArtist, tracks: [Track])> = .loading
    @State private var attempt = 0
    @Environment(\.openURL) private var openURL

    private struct Key: Equatable { let sort: Audius.ArtistSort; let attempt: Int }

    var body: some View {
        List {
            Group {
                LoadableRows(state: state, failure: "Audius isn't responding", retry: { attempt += 1 }) { page in
                    header(page.artist)
                    Picker("Order", selection: $sort) {
                        Text("Most played").tag(Audius.ArtistSort.plays)
                        Text("Newest").tag(Audius.ArtistSort.date)
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                    PlayAllRow(tracks: page.tracks, context: page.artist.name)
                    ForEach(page.tracks) { TrackRow(track: $0, list: page.tracks, context: page.artist.name) }
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .navigationTitle(state.value?.artist.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Key(sort: sort, attempt: attempt)) {
            await $state.load { [id, sort] in try await Audius.artist(id, sort: sort) }
        }
    }

    private func header(_ artist: AudiusArtist) -> some View {
        VStack(spacing: 10) {
            Artwork(address: artist.cover, size: 160, radius: 80)
            Text(artist.name).font(.title.bold())
            Text("\(Text("\(artist.followers) followers")) · \(Text("\(artist.trackCount) tracks"))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !artist.bio.isEmpty {
                Text(artist.bio)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
            }
            if let link = URL(string: artist.link) {
                Button("Open on Audius", systemImage: "safari") { openURL(link) }
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity)
        .listRowSeparator(.hidden)
    }
}
