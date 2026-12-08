import Foundation

/// The rules of the offline buffer (web `web/src/lib/offline.ts`): the song that plays and the
/// next few in the queue are kept on the device, so music goes on through a tunnel or a dropped
/// connection. The buffer cleans itself: songs not played for 3 days are deleted, and when it is
/// over its size the songs used longest ago go first. The current window is never deleted.
public enum BufferPlan {
    /// Songs not played for this long are deleted (milliseconds, like `UserData` times).
    public static let expiry: Double = 72 * 3600 * 1000

    public struct Entry: Sendable, Equatable {
        public let id: String
        public let bytes: Int64
        /// When it was last played or fetched.
        public let used: Double

        public init(id: String, bytes: Int64, used: Double) {
            self.id = id
            self.bytes = bytes
            self.used = used
        }
    }

    /// Whether a track can be kept: a stream of its own (not a station, not a song on the
    /// computer, not Mixcloud or SoundCloud, which play only in their own players).
    public static func canKeep(_ track: Track) -> Bool {
        guard !track.isLive, track.stream?.hasPrefix("/api/") == true, let source = track.sourceKind else { return false }
        return source != .local && !source.needsWidget
    }

    /// The current track and the next `ahead` ones that can be kept, in playing order.
    public static func window(queue: [Track], index: Int, ahead: Int) -> [Track] {
        guard queue.indices.contains(index) else { return [] }
        var seen = Set<String>()
        return queue[index..<min(queue.count, index + 1 + max(0, ahead))]
            .filter { canKeep($0) && seen.insert($0.id).inserted }
    }

    /// What to delete: songs past their expiry, then (used longest ago first) as many as it takes
    /// to get under `limit` bytes. Nothing in `window` is deleted.
    public static func deletions(_ entries: [Entry], window: Set<String>, limit: Int64, now: Double) -> [String] {
        var out: [String] = []
        var total = entries.reduce(0) { $0 + $1.bytes }
        for entry in entries.sorted(by: { $0.used < $1.used }) where !window.contains(entry.id) {
            guard now - entry.used > expiry || total > limit else { continue }
            out.append(entry.id)
            total -= entry.bytes
        }
        return out
    }
}
