import CryptoKit
import Foundation

/// A pasted Mixcloud link: one show, a playlist, or someone's shows.
public struct MixcloudLink: Sendable {
    public enum Kind: String, Sendable { case show, playlist, user }
    public let kind: Kind
    public let name: String
    public let tracks: [Track]
}

/// Mixcloud: DJ sets and radio shows. No key needed; the shows play only through Mixcloud's
/// own embedded player, so they are never downloaded.
public enum Mixcloud {
    static let api = "https://api.mixcloud.com"

    /// Mixcloud's genre tags (`/discover/<tag>/popular/`), with display names.
    public static let tags: [(id: String, name: String)] = [
        ("house", "House"), ("deep-house", "Deep House"), ("afro-house", "Afro House"), ("amapiano", "Amapiano"),
        ("techno", "Techno"), ("drum-and-bass", "Drum & Bass"), ("hip-hop", "Hip Hop"), ("soul", "Soul"),
        ("jazz", "Jazz"), ("ambient", "Ambient"),
    ]

    public static func search(_ query: String, count: Int = 40) async throws -> [Track] {
        try await HTTP.get(url("\(api)/search/?q=\(enc(query))&type=cloudcast&limit=\(count)"), as: DataList<Show>.self).items.compactMap(\.track)
    }

    /// The overall popular list is asked for as `all` (`/popular/` became someone's profile).
    public static func popular(tag: String = "", count: Int = 40) async throws -> [Track] {
        let path = tags.contains { $0.id == tag } ? tag : "all"
        return try await HTTP.get(url("\(api)/discover/\(path)/popular/?limit=\(count)"), as: DataList<Show>.self).items.compactMap(\.track)
    }

    /// A Mixcloud address inside free text (a pasted share message may contain more words).
    public static func find(in text: String) -> String? {
        text.firstMatch(of: /(?i)https?:\/\/(?:www\.|m\.)?mixcloud\.com\/[^\s"'<>]+/).map { String($0.output) }
    }

    /// Mixcloud's own pages, which are not a person, a show or a playlist.
    static let pages: Set = ["discover", "search", "upload", "dashboard", "settings", "live", "select", "categories", "tag", "pro", "about", "legal", "developers"]
    /// Tabs of someone's profile; all of them open that person's shows.
    static let profileTabs: Set = ["uploads", "shows", "favorites", "listens", "reposts", "stream", "hosts"]

    public static func resolve(_ address: String) async throws -> MixcloudLink {
        guard let u = URL(string: address), let host = u.host()?.lowercased(),
              ["mixcloud.com", "www.mixcloud.com", "m.mixcloud.com"].contains(host)
        else { throw SourceError("Not a Mixcloud link", status: 400) }
        let parts = u.pathComponents.filter { $0 != "/" }
        let wrong = SourceError("Paste a link to a Mixcloud show, playlist or profile", status: 400)
        guard (1...3).contains(parts.count), !pages.contains(parts[0].lowercased()) else { throw wrong }
        let path = "/" + parts.map(enc).joined(separator: "/") + "/"

        if parts.count == 1 || (parts.count == 2 && profileTabs.contains(parts[1])) {
            let user = "/" + enc(parts[0]) + "/"
            async let who: Named = get(user)
            async let list: DataList<Show> = get(user + "cloudcasts/?limit=100")
            let (w, l) = try await (who, list)
            return MixcloudLink(kind: .user, name: w.name.nonEmpty ?? w.username.nonEmpty ?? parts[0], tracks: l.items.compactMap(\.track))
        }
        if parts.count == 3 && parts[1] == "playlists" {
            async let playlist: Named = get(path)
            async let list: DataList<Show> = get(path + "cloudcasts/?limit=100")
            let (p, l) = try await (playlist, list)
            return MixcloudLink(kind: .playlist, name: p.name.nonEmpty ?? parts[2], tracks: l.items.compactMap(\.track))
        }
        guard parts.count == 2 else { throw wrong }
        guard let show = try await get(path, as: Show.self).track else {
            throw SourceError("This Mixcloud link doesn't exist or is private", status: 404)
        }
        return MixcloudLink(kind: .show, name: show.title, tracks: [show])
    }

    static func get<T: Decodable>(_ path: String, as type: T.Type = T.self) async throws -> T {
        do { return try await HTTP.get(url(api + path), as: T.self) }
        catch let e as SourceError where e.status == 404 {
            throw SourceError("This Mixcloud link doesn't exist or is private", status: 404)
        } catch {
            throw SourceError("Mixcloud is not responding", status: 502)
        }
    }

    struct Named: Decodable { let name: String?; let username: String? }

    struct Show: Decodable {
        struct Tag: Decodable { let name: String? }
        struct Pictures: Decodable {
            let large: String?
            let extraLarge: String?
            let square: String?
            enum CodingKeys: String, CodingKey { case large, extraLarge, square = "640wx640h" }
        }

        let key: String?
        let url: String?
        let name: String?
        let audioLength: Double?
        let createdTime: String?
        let tags: [Tag]?
        let pictures: Pictures?
        let user: Named?

        var track: Track? {
            guard let key, let name, let link = webURL(url), URL(string: link)?.host() == "www.mixcloud.com" else { return nil }
            return Track(
                id: "mixcloud:" + sha1(key).prefix(16),
                source: .mixcloud,
                title: name,
                artist: user?.name.nonEmpty ?? user?.username.nonEmpty ?? "Mixcloud",
                duration: audioLength ?? 0,
                cover: webURL(pictures?.square ?? pictures?.extraLarge ?? pictures?.large),
                stream: link, // played by the Mixcloud widget, never downloaded
                year: year(from: createdTime),
                genre: tags?.first?.name.nonEmpty,
                link: link
            )
        }
    }
}

/// Hex SHA-1, the same ids the web app derives from Mixcloud and SoundCloud addresses.
func sha1(_ text: String) -> String {
    Insecure.SHA1.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
}
