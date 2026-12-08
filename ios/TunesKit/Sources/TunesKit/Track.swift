import Foundation

/// Where a track comes from.
public enum Source: String, Sendable, CaseIterable, Codable {
    case audius, hearthis, mixcloud, radio, soundcloud, local

    public var name: String {
        switch self {
        case .audius: "Audius"
        case .hearthis: "hearthis.at"
        case .mixcloud: "Mixcloud"
        case .radio: "Radio"
        case .soundcloud: "SoundCloud"
        case .local: "Local"
        }
    }

    /// Mixcloud and SoundCloud play only inside their own embedded players.
    public var needsWidget: Bool { self == .mixcloud || self == .soundcloud }
}

/// One playable item: a song, a DJ set or a radio station.
///
/// The JSON shape is the web app's (`lib/types.ts`), and stream and cover addresses keep the
/// server's form (`/api/stream/…`, `/api/img?u=…`), so favorites, playlists and share links
/// mean the same thing in both apps. `Media` turns them into real addresses.
public struct Track: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var source: String?
    public var title: String
    public var artist: String?
    public var album: String?
    public var duration: Double?
    public var cover: String?
    public var stream: String?
    public var year: Int?
    public var genre: String?
    public var link: String?
    public var live: Bool?
    public var download: String?
    public var artistRef: String?
    /// SoundCloud links: `track`, `set` or `artist`.
    public var kind: String?

    public init(
        id: String, source: Source, title: String, artist: String? = nil, album: String? = nil,
        duration: Double? = nil, cover: String? = nil, stream: String? = nil, year: Int? = nil,
        genre: String? = nil, link: String? = nil, live: Bool? = nil, download: String? = nil,
        artistRef: String? = nil, kind: String? = nil
    ) {
        self.id = id
        self.source = source.rawValue
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.cover = cover
        self.stream = stream
        self.year = year
        self.genre = genre
        self.link = link
        self.live = live
        self.download = download
        self.artistRef = artistRef
        self.kind = kind
    }

    private enum CodingKeys: String, CodingKey {
        case id, source, title, artist, album, duration, cover, stream, year, genre, link, live, download, artistRef, kind
    }

    // Lenient like the web app: missing or odd fields never make a saved track unreadable.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(Loose.self, forKey: .id))?.string ?? ""
        source = try? c.decodeIfPresent(String.self, forKey: .source)
        let title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.title = title.isEmpty ? "Untitled" : title
        artist = try? c.decodeIfPresent(String.self, forKey: .artist)
        album = try? c.decodeIfPresent(String.self, forKey: .album)
        duration = (try? c.decodeIfPresent(Loose.self, forKey: .duration))?.number
        cover = try? c.decodeIfPresent(String.self, forKey: .cover)
        stream = try? c.decodeIfPresent(String.self, forKey: .stream)
        year = (try? c.decodeIfPresent(Loose.self, forKey: .year))?.number.map { Int($0) }
        genre = try? c.decodeIfPresent(String.self, forKey: .genre)
        link = try? c.decodeIfPresent(String.self, forKey: .link)
        live = try? c.decodeIfPresent(Bool.self, forKey: .live)
        download = try? c.decodeIfPresent(String.self, forKey: .download)
        artistRef = try? c.decodeIfPresent(String.self, forKey: .artistRef)
        kind = try? c.decodeIfPresent(String.self, forKey: .kind)
    }

    public var sourceKind: Source? { source.flatMap(Source.init(rawValue:)) }
    public var isLive: Bool { live == true }
    public var artistName: String { artist ?? "" }

    /// The id inside its source (`audius:abc` → `abc`).
    public var sourceID: String {
        guard let colon = id.firstIndex(of: ":") else { return id }
        return String(id[id.index(after: colon)...])
    }
}
