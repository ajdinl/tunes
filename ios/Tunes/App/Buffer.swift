import Foundation
import Observation
import TunesKit

/// The offline buffer: the song that plays and the next ones in the queue are fetched to the
/// device, so music goes on when the connection drops (a tunnel, leaving Wi-Fi). It cleans itself
/// (`BufferPlan`), and it lives in Caches, which iOS may also empty when the phone runs out of
/// space. Downloads are separate: the user keeps those until they remove them.
@Observable
final class Buffer {
    struct Settings: Codable, Equatable {
        var enabled = true
        /// Songs kept after the one that plays (sets are long, so two is plenty).
        var ahead = 2
        var limitMB = 2000
    }

    struct Entry: Codable {
        var file: String
        var bytes: Int64
        var used: Double
    }

    var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: Self.settingsKey)
            if !settings.enabled { stopWorker() }
            refresh()
        }
    }

    private(set) var entries: [String: Entry] = [:]
    /// The track being fetched now.
    private(set) var fetching: Track?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let downloads: Downloads
    @ObservationIgnored private var window: [Track] = []
    @ObservationIgnored private var worker: Task<Void, Never>?
    /// Tracks whose fetch failed, and when: they are tried again a minute later.
    @ObservationIgnored private var failures: [String: Date] = [:]

    private static let settingsKey = "tunes.buffer"
    private static let retryAfter: TimeInterval = 60
    /// "Last used" is written at most once a minute per song.
    private static let touchAfter: Double = 60_000

    init(downloads: Downloads, folder: URL = URL.cachesDirectory.appending(path: "Buffer", directoryHint: .isDirectory)) {
        self.downloads = downloads
        self.folder = folder
        settings = UserDefaults.standard.data(forKey: Self.settingsKey)
            .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let saved = try? Data(contentsOf: indexFile), let index = try? JSONDecoder().decode([String: Entry].self, from: saved) {
            // iOS may have emptied Caches in the meantime.
            entries = index.filter { FileManager.default.fileExists(atPath: folder.appending(path: $0.value.file).path) }
        }
        clean()
    }

    var totalBytes: Int64 { entries.values.reduce(0) { $0 + $1.bytes } }
    var limitBytes: Int64 { Int64(settings.limitMB) * 1_000_000 }

    /// The kept copy of a track, if it is complete and still there.
    func file(for track: Track) -> URL? {
        guard var entry = entries[track.id] else { return nil }
        let url = folder.appending(path: entry.file)
        guard FileManager.default.fileExists(atPath: url.path) else {
            entries[track.id] = nil
            save()
            return nil
        }
        let now = UserData.now()
        if now - entry.used > Self.touchAfter {
            entry.used = now
            entries[track.id] = entry
            save()
        }
        return url
    }

    /// Follows the player: keeps the current track and the next ones.
    func follow(queue: [Track], index: Int) {
        let wanted = BufferPlan.window(queue: queue, index: index, ahead: settings.ahead)
            .filter { !downloads.isDownloaded($0) }
        guard wanted.map(\.id) != window.map(\.id) else { return }
        window = wanted
        refresh()
    }

    /// Empties the buffer (the window is fetched again while music plays).
    func clear() {
        stopWorker()
        for entry in entries.values { try? FileManager.default.removeItem(at: folder.appending(path: entry.file)) }
        entries.removeAll()
        save()
        refresh()
    }

    // MARK: - Fetching

    private func refresh() {
        clean()
        if let fetching, !window.contains(where: { $0.id == fetching.id }) { stopWorker() }
        startWorker()
    }

    private var next: Track? {
        guard settings.enabled else { return nil }
        return window.first { track in
            entries[track.id] == nil && !downloads.isDownloaded(track)
                && (failures[track.id].map { Date.now.timeIntervalSince($0) > Self.retryAfter } ?? true)
        }
    }

    private func startWorker() {
        guard worker == nil, next != nil else { return }
        worker = Task {
            while let track = next, !Task.isCancelled {
                fetching = track
                if await fetch(track) {
                    failures[track.id] = nil
                } else if !Task.isCancelled {
                    failures[track.id] = .now
                }
                fetching = nil
                clean()
            }
            worker = nil
            // A failed track is tried again once its wait is over.
            if let wait = failures.values.map({ Self.retryAfter - Date.now.timeIntervalSince($0) }).min(), wait > 0,
               window.contains(where: { failures[$0.id] != nil }) {
                try? await Task.sleep(for: .seconds(wait + 1))
                startWorker()
            }
        }
    }

    private func stopWorker() {
        worker?.cancel()
        worker = nil
        fetching = nil
    }

    private func fetch(_ track: Track) async -> Bool {
        guard let url = Media.streamURL(track) else { return false }
        do {
            let (temp, response) = try await URLSession.shared.download(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), !Task.isCancelled else {
                try? FileManager.default.removeItem(at: temp)
                return false
            }
            let name = Downloads.fileName(for: track, type: http.mimeType, suggested: response.suggestedFilename)
            let target = folder.appending(path: name)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: temp, to: target)
            let bytes = (try? FileManager.default.attributesOfItem(atPath: target.path)[.size] as? Int64) ?? 0
            entries[track.id] = Entry(file: name, bytes: bytes, used: UserData.now())
            save()
            return true
        } catch {
            return false
        }
    }

    // MARK: - Cleaning

    /// Deletes expired songs and, over the size limit, the ones used longest ago.
    private func clean() {
        let list = entries.map { BufferPlan.Entry(id: $0.key, bytes: $0.value.bytes, used: $0.value.used) }
        let gone = BufferPlan.deletions(list, window: Set(window.map(\.id)), limit: limitBytes, now: UserData.now())
        guard !gone.isEmpty else { return }
        for id in gone {
            if let entry = entries.removeValue(forKey: id) {
                try? FileManager.default.removeItem(at: folder.appending(path: entry.file))
            }
        }
        save()
    }

    private var indexFile: URL { folder.appending(path: "index.json") }

    private func save() {
        try? JSONEncoder().encode(entries).write(to: indexFile, options: .atomic)
    }
}
