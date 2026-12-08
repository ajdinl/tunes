import SwiftUI
import TunesKit

/// Everything kept on the phone, and what is still downloading.
struct DownloadsView: View {
    @Environment(Downloads.self) private var downloads
    @State private var confirmsClear = false

    var body: some View {
        let tracks = downloads.tracks
        List {
            Group {
                if !downloads.queue.isEmpty {
                    Section("Downloading") {
                        ForEach(downloads.queue) { track in
                            HStack(spacing: 12) {
                                Artwork(address: track.cover, source: track.sourceKind, size: 40)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(track.title).lineLimit(1)
                                    if track.id == downloads.queue.first?.id {
                                        ProgressView(value: downloads.progress)
                                    } else {
                                        Text("Waiting").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .swipeActions { Button("Cancel", role: .destructive) { downloads.remove(track) } }
                        }
                    }
                }
                if tracks.isEmpty && downloads.queue.isEmpty {
                    ContentUnavailableView("Nothing downloaded yet.", systemImage: "arrow.down.circle",
                                           description: Text("Download songs and sets from their menu, or a whole playlist, to listen without a connection."))
                        .listRowSeparator(.hidden)
                }
                if !tracks.isEmpty {
                    Section {
                        PlayAllRow(tracks: tracks, context: String(localized: "Downloads"))
                        ForEach(tracks) { TrackRow(track: $0, list: tracks, context: String(localized: "Downloads")) }
                            .onDelete { rows in rows.map { tracks[$0] }.forEach(downloads.remove) }
                    } header: {
                        Text("\(tracks.count) downloaded, \(ByteCountFormatter.string(fromByteCount: downloads.totalBytes, countStyle: .file))")
                    }
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .navigationTitle("Downloads")
        .toolbar {
            if !tracks.isEmpty {
                Button("Remove all downloads", systemImage: "trash", role: .destructive) { confirmsClear = true }
            }
        }
        .confirmationDialog("Remove all downloads from this phone?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Remove all downloads", role: .destructive) { downloads.removeAll() }
        }
    }
}

/// Downloads every song of a list that can be downloaded.
struct DownloadAllButton: View {
    let tracks: [Track]
    @Environment(Downloads.self) private var downloads
    @Environment(Router.self) private var router

    var body: some View {
        let missing = tracks.filter { Downloads.canDownload($0) && !downloads.isDownloaded($0) }
        if !missing.isEmpty {
            Button("Download all (\(missing.count))", systemImage: "arrow.down.circle") {
                let queued = downloads.download(missing)
                router.message = String(localized: "Downloading \(queued) songs")
            }
        }
    }
}

/// The small mark on a downloaded (or downloading) track.
struct DownloadMark: View {
    let track: Track
    @Environment(Downloads.self) private var downloads

    var body: some View {
        if downloads.isDownloaded(track) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Downloaded")
        } else if downloads.queue.first?.id == track.id {
            ProgressView(value: downloads.progress)
                .progressViewStyle(.circular)
                .controlSize(.mini)
        } else if downloads.isQueued(track) {
            Image(systemName: "clock")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Waiting to download")
        }
    }
}
