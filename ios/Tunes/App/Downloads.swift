import Foundation
import Observation
import TunesKit

/// Songs and sets kept on the phone for listening without a connection. They stay until
/// removed. One download runs at a time; unfinished ones continue the next time the app opens.
@Observable
final class Downloads {
    struct Item: Codable {
        var track: Track
        var file: String
        var bytes: Int64
        var at: Double
    }

    private(set) var items: [String: Item] = [:]
    /// Waiting or running downloads, in order.
    private(set) var queue: [Track] = []
    /// How far the running download is (0…1).
    private(set) var progress: Double = 0

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var worker: Task<Void, Never>?

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "Downloads", directoryHint: .isDirectory)) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Downloads can be fetched again; they shouldn't fill the user's iCloud backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = folder
        try? url.setResourceValues(values)
        if let saved = try? Data(contentsOf: indexFile), let index = try? JSONDecoder().decode(Index.self, from: saved) {
            items = index.items.filter { FileManager.default.fileExists(atPath: folder.appending(path: $0.value.file).path) }
            queue = index.queue
        }
        startWorker()
    }

    /// Like the web app: online songs whose source allows keeping a copy. hearthis.at only where
    /// the DJ enabled downloads; Mixcloud and stations never.
    static func canDownload(_ track: Track) -> Bool {
        guard !track.isLive, track.stream?.hasPrefix("/api/") == true, track.sourceKind != .local else { return false }
        return track.sourceKind != .hearthis || track.download != nil
    }

    func isDownloaded(_ track: Track) -> Bool { items[track.id] != nil }
    func isQueued(_ track: Track) -> Bool { queue.contains { $0.id == track.id } }
    var isDownloading: Bool { !queue.isEmpty }

    /// The local file of a downloaded track.
    func file(for track: Track) -> URL? {
        items[track.id].map { folder.appending(path: $0.file) }
    }

    var tracks: [Track] { items.values.sorted { $0.at > $1.at }.map(\.track) }
    var totalBytes: Int64 { items.values.reduce(0) { $0 + $1.bytes } }

    /// Queues the tracks that can be downloaded and aren't yet; returns how many.
    @discardableResult
    func download(_ tracks: [Track]) -> Int {
        let new = tracks.filter { Self.canDownload($0) && !isDownloaded($0) && !isQueued($0) }
        queue.append(contentsOf: new)
        save()
        startWorker()
        return new.count
    }

    func remove(_ track: Track) {
        if let i = queue.firstIndex(where: { $0.id == track.id }) {
            queue.remove(at: i)
            if i == 0 { restartWorker() }
        }
        if let item = items.removeValue(forKey: track.id) {
            try? FileManager.default.removeItem(at: folder.appending(path: item.file))
        }
        save()
    }

    func removeAll() {
        for track in tracks { remove(track) }
        queue.removeAll()
        restartWorker()
        save()
    }

    // MARK: - Fetching

    private func restartWorker() {
        worker?.cancel()
        worker = nil
        startWorker()
    }

    private func startWorker() {
        guard worker == nil, !queue.isEmpty else { return }
        worker = Task {
            while let track = queue.first, !Task.isCancelled {
                progress = 0
                let ok = await fetch(track)
                if Task.isCancelled { break }
                if queue.first?.id == track.id { queue.removeFirst() }
                if !ok { failed += 1 }
                save()
            }
            worker = nil
        }
    }

    /// Downloads that failed since the app opened (no connection, a source that refused).
    private(set) var failed = 0

    private func fetch(_ track: Track) async -> Bool {
        guard let url = Media.streamURL(track) else { return false }
        let watcher = ProgressWatcher { [weak self] fraction in
            Task { @MainActor in if self?.queue.first?.id == track.id { self?.progress = fraction } }
        }
        do {
            let (temp, response) = try await URLSession.shared.download(from: url, delegate: watcher)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return false }
            let name = Self.fileName(for: track, type: http.mimeType, suggested: response.suggestedFilename)
            let target = folder.appending(path: name)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: temp, to: target)
            let bytes = (try? FileManager.default.attributesOfItem(atPath: target.path)[.size] as? Int64) ?? 0
            items[track.id] = Item(track: track, file: name, bytes: bytes, at: UserData.now())
            return true
        } catch {
            return false
        }
    }

    /// A file name AVPlayer can play: the extension tells it the format.
    nonisolated static func fileName(for track: Track, type: String?, suggested: String?) -> String {
        let ext = switch type ?? "" {
        case "audio/mp4", "audio/x-m4a", "audio/aac": "m4a"
        case "audio/ogg", "audio/opus": "ogg"
        case "audio/flac", "audio/x-flac": "flac"
        case "audio/wav", "audio/x-wav": "wav"
        default: (suggested.map { URL(fileURLWithPath: $0).pathExtension }).flatMap { $0.isEmpty ? nil : $0.lowercased() } ?? "mp3"
        }
        let safe = track.id.map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return String(safe) + "." + ext
    }

    // MARK: - Index

    private struct Index: Codable {
        var items: [String: Item]
        var queue: [Track]
    }

    private var indexFile: URL { folder.appending(path: "index.json") }

    private func save() {
        let index = Index(items: items, queue: queue)
        try? JSONEncoder().encode(index).write(to: indexFile, options: .atomic)
    }
}

/// Reports a download's progress.
private final class ProgressWatcher: NSObject, URLSessionDownloadDelegate {
    private let report: @Sendable (Double) -> Void

    init(report: @escaping @Sendable (Double) -> Void) {
        self.report = report
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                                totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        report(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
}
