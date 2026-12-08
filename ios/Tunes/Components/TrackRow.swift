import SwiftUI
import TunesKit

/// A song, set or station in a list. Tapping plays `list` from this track.
struct TrackRow: View {
    let track: Track
    let list: [Track]
    var context: String?

    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Appearance.self) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCurrent: Bool { player.track?.id == track.id }

    var body: some View {
        Button {
            if isCurrent { player.toggle(); return }
            let start = list.firstIndex(of: track) ?? 0
            player.play(list, from: start, shuffle: false, context: context.map(PlayContext.init(label:)))
        } label: {
            HStack(spacing: 12) {
                Artwork(address: track.cover, source: track.sourceKind, size: 48)
                    .overlay {
                        if isCurrent {
                            Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying && !reduceMotion && !UITesting.isOn)
                                .font(.headline)
                                .foregroundStyle(.tint)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(.black.opacity(0.55))
                        }
                    }
                    .clipShape(.rect(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .foregroundStyle(.accent(when: isCurrent, else: .primary))
                        .lineLimit(1)
                    Text(Format.subtitle(track))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                DownloadMark(track: track)
                if library.isFavorite(track) {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Favorite")
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu { TrackMenu(track: track) }
        .swipeActions(edge: .leading) {
            Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { player.playNext([track]) }
                .tint(appearance.accentColor)
        }
        .swipeActions(edge: .trailing) {
            Button("Add to queue", systemImage: "text.badge.plus") { player.addToQueue([track]) }
                .tint(.indigo)
        }
    }
}

/// Actions for one track: in long-press menus and in the full-screen player.
struct TrackMenu: View {
    let track: Track
    var showsQueueActions = true

    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @Environment(Downloads.self) private var downloads
    @Environment(\.openURL) private var openURL

    var body: some View {
        if showsQueueActions {
            Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { player.playNext([track]) }
            Button("Add to queue", systemImage: "text.badge.plus") { player.addToQueue([track]) }
        }
        if !track.isLive {
            AddToPlaylistMenu(tracks: [track])
        }
        if Downloads.canDownload(track) {
            if downloads.isDownloaded(track) || downloads.isQueued(track) {
                Button("Remove download", systemImage: "trash") { downloads.remove(track) }
            } else {
                Button("Download", systemImage: "arrow.down.circle") { downloads.download([track]) }
            }
        }
        if track.isLive {
            let saved = library.isSavedStation(track)
            Button(saved ? "Remove from my stations" : "Save to my stations", systemImage: saved ? "star.slash" : "star") {
                library.toggleStation(track)
            }
        } else {
            let favorite = library.isFavorite(track)
            Button(favorite ? "Remove from favorites" : "Add to favorites", systemImage: favorite ? "heart.slash" : "heart") {
                library.toggleFavorite(track)
            }
        }
        if let ref = track.artistRef, ref.hasPrefix("audius:") {
            Button("Go to artist", systemImage: "person") {
                router.open(.artist(id: String(ref.dropFirst("audius:".count))))
            }
        }
        if let link = track.link.flatMap(URL.init(string:)) {
            Button(track.isLive ? "Station website" : "Open on \(track.sourceKind?.name ?? "the web")", systemImage: "safari") {
                openURL(link)
            }
            ShareLink(item: link) { Label("Share", systemImage: "square.and.arrow.up") }
        }
    }
}
