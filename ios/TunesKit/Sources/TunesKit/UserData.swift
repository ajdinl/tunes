import Foundation

/// A saved playlist.
public struct Playlist: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var created: Double
    public var updated: Double
    public var tracks: [Track]
}

/// The user's data and the rules for changing it (the same rules as `lib/data.ts`).
/// Timestamps are milliseconds since 1970 and the JSON shape is the web app's, so data can
/// move between the two apps.
public struct UserData: Codable, Sendable, Equatable {
    public struct Favorite: Codable, Sendable, Equatable { public var track: Track; public var at: Double }
    public struct Play: Codable, Sendable, Equatable { public var track: Track; public var at: Double }

    public static let historyLimit = 5000

    public var version = 1
    public var favorites: [String: Favorite] = [:]
    public var playlists: [Playlist] = []
    /// Oldest first.
    public var history: [Play] = []
    public var playCounts: [String: Int] = [:]
    public var lastPlayed: [String: Double] = [:]
    public var radioStations: [String: Track] = [:]

    public init() {}

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        favorites = (try? c.decodeIfPresent([String: Favorite].self, forKey: .favorites)) ?? [:]
        playlists = (try? c.decodeIfPresent([Playlist].self, forKey: .playlists)) ?? []
        history = (try? c.decodeIfPresent([Play].self, forKey: .history)) ?? []
        playCounts = (try? c.decodeIfPresent([String: Int].self, forKey: .playCounts)) ?? [:]
        lastPlayed = (try? c.decodeIfPresent([String: Double].self, forKey: .lastPlayed)) ?? [:]
        radioStations = (try? c.decodeIfPresent([String: Track].self, forKey: .radioStations)) ?? [:]
    }

    public static func now() -> Double { Date().timeIntervalSince1970 * 1000 }

    // MARK: - Favorites and stations

    public func isFavorite(_ id: String) -> Bool { favorites[id] != nil }

    /// Returns whether the track is a favorite afterwards.
    @discardableResult
    public mutating func toggleFavorite(_ track: Track, at: Double = now()) -> Bool {
        if favorites.removeValue(forKey: track.id) != nil { return false }
        favorites[track.id] = Favorite(track: track, at: at)
        return true
    }

    /// Favorites, newest first.
    public var favoriteTracks: [Track] {
        favorites.values.sorted { $0.at > $1.at }.map(\.track)
    }

    public func isSavedStation(_ id: String) -> Bool { radioStations[id] != nil }

    @discardableResult
    public mutating func toggleStation(_ track: Track) -> Bool {
        if radioStations.removeValue(forKey: track.id) != nil { return false }
        radioStations[track.id] = track
        return true
    }

    public var stations: [Track] {
        radioStations.values.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    // MARK: - History

    /// Everything that started playing goes into the history. Returns false when the play
    /// isn't counted: the same track was counted less than its own length ago (the app was
    /// reopened, not a second listen).
    @discardableResult
    public mutating func addHistory(_ track: Track, at: Double = now()) -> Bool {
        let gap = (track.isLive ? 30 * 60 : max(track.duration ?? 0, 60)) * 1000
        if let last = lastPlayed[track.id], at - last >= 0, at - last < gap { return false }
        history.append(Play(track: track, at: at))
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        playCounts[track.id, default: 0] += 1
        lastPlayed[track.id] = at
        return true
    }

    public mutating func clearHistory() {
        history = []
        playCounts = [:]
        lastPlayed = [:]
    }

    /// Unique tracks, most recently played first.
    public func recentlyPlayed(limit: Int) -> [Track] {
        var seen = Set<String>()
        var list: [Track] = []
        for play in history.reversed() where list.count < limit && seen.insert(play.track.id).inserted {
            list.append(play.track)
        }
        return list
    }

    // MARK: - Playlists

    @discardableResult
    public mutating func createPlaylist(_ name: String, tracks: [Track] = [], at: Double = now()) -> Playlist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = Playlist(id: UUID().uuidString.lowercased(), name: String((trimmed.isEmpty ? "New playlist" : trimmed).prefix(120)),
                         created: at, updated: at, tracks: tracks)
        playlists.append(p)
        return p
    }

    public mutating func updatePlaylist(_ id: String, at: Double = now(), _ change: (inout Playlist) -> Void) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        change(&playlists[i])
        playlists[i].name = String(playlists[i].name.prefix(120))
        playlists[i].updated = at
    }

    public mutating func deletePlaylist(_ id: String) {
        playlists.removeAll { $0.id == id }
    }
}

// MARK: - Smart playlists

/// Playlists Tunes makes from the history and favorites (the ones that need no local files).
public enum SmartPlaylist: String, CaseIterable, Identifiable, Sendable {
    case mostPlayed = "most-played", forgotten, online

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .mostPlayed: "Most played"
        case .forgotten: "Forgotten favorites"
        case .online: "Discovered online"
        }
    }

    public var about: String {
        switch self {
        case .mostPlayed: "Songs you play the most"
        case .forgotten: "Favorites not played in over a month"
        case .online: "Favorites you found online"
        }
    }
}

extension UserData {
    public func tracks(for smart: SmartPlaylist, now: Double = now()) -> [Track] {
        let favs = favoriteTracks.filter { !$0.isLive }
        switch smart {
        case .mostPlayed:
            var latest: [String: Track] = [:]
            for play in history { latest[play.track.id] = play.track }
            return latest.values.filter { !$0.isLive && playCounts[$0.id, default: 0] > 0 }
                .sorted { playCounts[$0.id, default: 0] > playCounts[$1.id, default: 0] }
                .prefix(50).map(\.self)
        case .forgotten:
            let month = 30 * 864e5
            return Array(favs.filter { lastPlayed[$0.id].map { now - $0 > month } ?? true }.shuffled().prefix(50))
        case .online:
            return favs.filter { $0.sourceKind != .local }
        }
    }
}
