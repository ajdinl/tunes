import Foundation
import Observation
import TunesKit

/// The user's favorites, stations, playlists and history (`UserData`), kept in a JSON file
/// in Application Support. Writes are batched; `saveNow()` runs when the app leaves the screen.
@Observable
final class Library {
    private(set) var data: UserData
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    init(file: URL = URL.applicationSupportDirectory.appending(path: "library.json")) {
        self.file = file
        let saved = try? Data(contentsOf: file)
        data = saved.flatMap { try? JSONDecoder().decode(UserData.self, from: $0) } ?? UserData()
    }

    /// Changes the data and saves it shortly after.
    @discardableResult
    func change<T>(_ body: (inout UserData) -> T) -> T {
        let result = body(&data)
        scheduleSave()
        return result
    }

    func isFavorite(_ track: Track) -> Bool { data.isFavorite(track.id) }
    func isSavedStation(_ track: Track) -> Bool { data.isSavedStation(track.id) }
    func toggleFavorite(_ track: Track) { change { $0.toggleFavorite(track) } }
    func toggleStation(_ track: Track) { change { $0.toggleStation(track) } }

    func saveNow() {
        pendingSave?.cancel()
        pendingSave = nil
        Self.write(data, to: file)
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let snapshot = data
        let file = file
        pendingSave = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            Self.write(snapshot, to: file)
        }
    }

    nonisolated private static func write(_ data: UserData, to file: URL) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            print("Tunes: saving the library failed: \(error)")
        }
    }
}
