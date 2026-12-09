import SwiftUI
import TunesKit

/// Favorites, stations, history and smart playlists.
struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Router.self) private var router

    var body: some View {
        List {
            Group {
                Section {
                    link(.favorites, "Favorites", "heart.fill", count: library.data.favorites.count)
                    link(.stations, "My stations", "star.fill", count: library.data.radioStations.count)
                    link(.history, "History", "clock.fill", count: nil)
                    link(.downloads, "Downloads", "arrow.down.circle.fill", count: downloads.items.count)
                    link(.soundcloudLibrary, "SoundCloud", "cloud.fill", count: nil)
                }
                Section {
                    ForEach(library.data.playlists.sorted { $0.updated > $1.updated }) { playlist in
                        NavigationLink(value: Route.playlist(id: playlist.id)) {
                            HStack(spacing: 12) {
                                Artwork(address: playlist.tracks.first?.cover, size: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name).lineLimit(1)
                                    Text("\(playlist.tracks.count) songs").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Button("New playlist", systemImage: "plus") { router.newPlaylist = [] }
                } header: {
                    Text("Playlists")
                }
                Section("Smart playlists") {
                    ForEach(SmartPlaylist.allCases) { s in
                        link(.smart(s), LocalizedStringKey(s.name), s.icon, count: nil)
                    }
                }
            }
            .themedRows(grouped: true)
        }
        .navigationTitle("Library")
        .toolbar { SettingsButton() }
    }

    private func link(_ route: Route, _ title: LocalizedStringKey, _ icon: String, count: Int?) -> some View {
        NavigationLink(value: route) {
            LabeledContent {
                if let count { Text("\(count)") }
            } label: {
                Label { Text(title) } icon: { Image(systemName: icon).foregroundStyle(.tint) }
            }
        }
    }
}

/// Opens Settings from a screen's toolbar.
struct SettingsButton: ToolbarContent {
    @Environment(Router.self) private var router

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("Settings", systemImage: "gearshape") { router.open(.settings) }
        }
    }
}
