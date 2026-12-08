import Foundation

/// Lyrics from LRCLIB (an open database). Wrong lyrics are worse than none, so a result is
/// used only when artist, title and length all match the song (`lib/sources.ts` rules).
public enum Lyrics {
    public struct Result: Sendable, Equatable {
        public let synced: [Line]
        public let plain: String?
        public let instrumental: Bool
    }

    public struct Line: Sendable, Equatable {
        public let time: Double
        public let text: String
    }

    struct Hit: Decodable {
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let syncedLyrics: String?
        let plainLyrics: String?
        let instrumental: Bool?
    }

    private static let cache = Cache()

    /// Lyrics for a track, or nil when there are none (or none we can trust).
    public static func find(for track: Track) async throws -> Result? {
        let duration = track.duration ?? 0
        guard let artist = track.artist.nonEmpty, !track.isLive, duration > 0, duration <= 20 * 60 else { return nil }
        let title = track.title
        let key = "\(artist)|\(title)|\(Int(duration.rounded()))".lowercased()
        if let cached = await cache.get(key) { return cached.value }

        var hit: Hit?
        let base = "artist_name=\(enc(clean(artist)))&track_name=\(enc(clean(title)))"
        do {
            let album = track.album.nonEmpty.map { "&album_name=" + enc($0) } ?? ""
            let found = try await HTTP.get(url("https://lrclib.net/api/get?\(base)\(album)&duration=\(Int(duration.rounded()))"), as: Hit.self, timeout: 8)
            hit = sameSong(found, artist: artist, title: title, duration: duration) ? found : nil
        } catch let e as SourceError where e.status == 404 || e.status == 400 {}
        if hit == nil {
            let list = try await HTTP.get(url("https://lrclib.net/api/search?\(base)"), as: LossyList<Hit>.self, timeout: 8).items
            hit = list.filter { sameSong($0, artist: artist, title: title, duration: duration) }
                .sorted { a, b in
                    if (a.syncedLyrics != nil) != (b.syncedLyrics != nil) { return a.syncedLyrics != nil }
                    return abs((a.duration ?? 0) - duration) < abs((b.duration ?? 0) - duration)
                }
                .first
        }
        let result = hit.flatMap { h -> Result? in
            let synced = parseLRC(h.syncedLyrics ?? "")
            let plain = h.plainLyrics.nonEmpty
            guard !synced.isEmpty || plain != nil || h.instrumental == true else { return nil }
            return Result(synced: synced, plain: plain, instrumental: h.instrumental == true)
        }
        await cache.set(key, result)
        return result
    }

    /// "Song (Remastered 2011)" → "Song", for the query only.
    static func clean(_ s: String) -> String {
        s.replacing(/(?i)\s*[(\[][^)\]]*(remaster|live|version|mix|edit)[^)\]]*[)\]]/, with: "").trimmingCharacters(in: .whitespaces)
    }

    /// A comparable form of a title or artist: no accents, brackets, "feat." or punctuation.
    public static func key(_ s: String?) -> String {
        let plain = String(String.UnicodeScalarView((s ?? "").lowercased().decomposedStringWithCanonicalMapping.unicodeScalars
            .filter { !(0x300...0x36F).contains($0.value) }))
        return plain
            .replacing(/\s*[(\[][^)\]]*[)\]]/, with: " ")
            .replacing(/\s+(feat\.?|ft\.?|featuring)\s.*$/, with: "")
            .replacing(/\s+-\s+(remaster|live|radio edit|single version).*$/, with: "")
            .replacing("&", with: " and ")
            .replacing(/[^a-z0-9]+/, with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    /// The first artist of "A, B & C feat. D".
    public static func mainArtist(_ s: String?) -> String {
        let first = (s ?? "").split(separator: /(?i)\s*(?:,|&|\bx\b|\band\b|\bfeat\.?|\bft\.?|\bvs\.?)\s*/, maxSplits: 1).first
        return key(first.map(String.init))
    }

    static func sameSong(_ hit: Hit?, artist: String, title: String, duration: Double) -> Bool {
        guard let hit, !key(title).isEmpty, key(hit.trackName) == key(title) else { return false }
        let a = key(artist)
        guard !a.isEmpty, a == key(hit.artistName) || mainArtist(artist) == mainArtist(hit.artistName) else { return false }
        // LRCLIB itself treats ±2 s as the same recording; allow 3 s. Without a length we can't be sure.
        guard duration > 0 else { return false }
        if let d = hit.duration, d > 0, abs(d - duration) > 3 { return false }
        return true
    }

    /// "[01:23.45] text" lines, sorted by time; lines without a time are skipped.
    public static func parseLRC(_ text: String) -> [Line] {
        var lines: [Line] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let stamps = raw.matches(of: /\[(\d+):(\d+(?:\.\d+)?)\]/)
            guard let last = stamps.last else { continue }
            let words = raw[last.range.upperBound...].trimmingCharacters(in: .whitespaces)
            for s in stamps {
                if let m = Double(s.output.1), let sec = Double(s.output.2) { lines.append(Line(time: m * 60 + sec, text: words)) }
            }
        }
        return lines.sorted { $0.time < $1.time }
    }

    private actor Cache {
        struct Entry { let value: Result? }
        private var entries: [String: Entry] = [:]
        func get(_ key: String) -> Entry? { entries[key] }
        func set(_ key: String, _ value: Result?) { entries[key] = Entry(value: value) }
    }
}
