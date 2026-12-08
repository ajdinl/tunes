import SwiftUI
import TunesKit

/// One playlist: play, reorder, remove songs, rename, download, delete.
struct PlaylistView: View {
    let id: String

    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmsDelete = false

    var body: some View {
        if let playlist = library.data.playlists.first(where: { $0.id == id }) {
            List {
                Group {
                    if playlist.tracks.isEmpty {
                        ContentUnavailableView("This playlist is empty.", systemImage: "music.note.list",
                                               description: Text("Add songs with “Add to playlist” in a song's menu."))
                            .listRowSeparator(.hidden)
                    } else {
                        PlayAllRow(tracks: playlist.tracks, context: playlist.name)
                        ForEach(Array(playlist.tracks.enumerated()), id: \.offset) { _, track in
                            TrackRow(track: track, list: playlist.tracks, context: playlist.name)
                        }
                        .onMove { from, to in library.change { $0.updatePlaylist(id) { $0.tracks.move(fromOffsets: from, toOffset: to) } } }
                        .onDelete { rows in library.change { $0.updatePlaylist(id) { $0.tracks.remove(atOffsets: rows) } } }
                    }
                }
                .themedRows()
            }
            .listStyle(.plain)
            .navigationTitle(playlist.name)
            .toolbar {
                #if os(iOS)
                if !playlist.tracks.isEmpty { ToolbarItem { EditButton() } }
                #endif
                ToolbarItem {
                    Menu("More", systemImage: "ellipsis") {
                        DownloadAllButton(tracks: playlist.tracks)
                        Button("Rename", systemImage: "pencil") {
                            newName = playlist.name
                            renaming = true
                        }
                        Button("Delete playlist", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                    }
                }
            }
            .alert("Rename playlist", isPresented: $renaming) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { library.change { $0.updatePlaylist(id) { $0.name = name } } }
                }
            }
            .confirmationDialog("Delete “\(playlist.name)”? The songs stay where they came from.", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete playlist", role: .destructive) {
                    dismiss()
                    library.change { $0.deletePlaylist(id) }
                }
            }
        } else {
            ContentUnavailableView("This playlist was deleted.", systemImage: "music.note.list")
        }
    }
}

/// Asks for a name and makes a playlist, with `tracks` already in it.
struct NewPlaylistAlert: ViewModifier {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @State private var name = ""

    func body(content: Content) -> some View {
        @Bindable var router = router
        content.alert("New playlist", isPresented: Binding(get: { router.newPlaylist != nil }, set: { if !$0 { router.newPlaylist = nil } })) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) { name = "" }
            Button("Create") {
                let tracks = router.newPlaylist ?? []
                library.change { $0.createPlaylist(name, tracks: tracks) }
                name = ""
                if !tracks.isEmpty { router.message = String(localized: "Added to the playlist") }
            }
        }
    }
}

/// "Add to playlist" in a track's menu: each playlist, or a new one.
struct AddToPlaylistMenu: View {
    let tracks: [Track]

    @Environment(Library.self) private var library
    @Environment(Router.self) private var router

    var body: some View {
        Menu("Add to playlist", systemImage: "text.badge.plus") {
            Button("New playlist…", systemImage: "plus") { router.newPlaylist = tracks }
            ForEach(library.data.playlists.sorted { $0.updated > $1.updated }) { playlist in
                Button(playlist.name) {
                    library.change { $0.updatePlaylist(playlist.id) { $0.tracks.append(contentsOf: tracks) } }
                    router.message = String(localized: "Added to “\(playlist.name)”")
                }
            }
        }
    }
}
