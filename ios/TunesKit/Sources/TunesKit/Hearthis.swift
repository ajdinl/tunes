import Foundation

/// hearthis.at: DJ mixes and electronic music, uploaded by the DJs and producers themselves.
/// Its terms allow downloading only where the uploader enabled it.
public enum Hearthis {
    static let api = "https://api-v2.hearthis.at"

    /// The genres hearthis.at sorts its popular lists by (`category`), with display names.
    public static let genres: [(id: String, name: String)] = [
        ("afrohouse", "Afro House"), ("amapiano", "Amapiano"), ("house", "House"), ("deephouse", "Deep House"),
        ("techno", "Techno"), ("drumandbass", "Drum & Bass"), ("hiphop", "Hip Hop"), ("chillout", "Chillout"),
    ]

    public static func search(_ query: String, count: Int = 40) async throws -> [Track] {
        try await list("\(api)/search/?t=\(enc(query))&page=1&count=\(count)")
    }

    public static func popular(genre: String = "", count: Int = 40) async throws -> [Track] {
        let category = genres.contains { $0.id == genre } ? "&category=\(genre)" : ""
        return try await list("\(api)/feed/?type=popular\(category)&page=1&count=\(count)")
    }

    /// hearthis.at answers an empty search with `false` instead of a list.
    static func list(_ address: String) async throws -> [Track] {
        let answer = try await HTTP.get(url(address), as: Answer.self)
        return answer.tracks.compactMap(\.track)
    }

    struct Answer: Decodable {
        let tracks: [Raw]
        init(from decoder: any Decoder) throws {
            tracks = (try? LossyList<Raw>(from: decoder).items) ?? []
        }
    }

    struct Raw: Decodable {
        struct User: Decodable { let username: String? }

        let id: Loose
        let title: String
        let duration: Loose?
        let genre: String?
        let releaseDate: String?
        let `private`: Loose?
        let permalinkUrl: String?
        let artworkUrl: String?
        let thumbHires: String?
        let streamUrl: String?
        let downloadable: Loose?
        let downloadUrl: String?
        let user: User?

        var track: Track? {
            guard !id.string.isEmpty, let stream = webURL(streamUrl), self.private?.string != "1" else { return nil }
            return Track(
                id: "hearthis:" + id.string,
                source: .hearthis,
                title: title,
                artist: user?.username.nonEmpty ?? "hearthis.at",
                duration: duration?.number ?? 0,
                cover: webURL(artworkUrl.nonEmpty ?? thumbHires),
                stream: "/api/stream/url?u=" + enc(stream),
                year: year(from: releaseDate),
                genre: genre.nonEmpty,
                link: webURL(permalinkUrl),
                download: downloadable?.string == "1" ? webURL(downloadUrl) : nil
            )
        }
    }
}
