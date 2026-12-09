import Foundation

/// SoundCloud links. SoundCloud's API needs a paid key, so a link is only checked and named
/// through oEmbed, and plays in SoundCloud's own embedded player (`soundcloud` in
/// `lib/sources.ts`, the same ids and addresses).
public enum SoundCloud {
    static let hosts: Set = ["soundcloud.com", "www.soundcloud.com", "m.soundcloud.com"]
    /// The share button's short links, which redirect to the real page.
    static let shortHosts: Set = ["on.soundcloud.com", "snd.sc"]
    /// SoundCloud's own pages, which are not a track, a set or someone's profile.
    static let pages: Set = [
        "discover", "stream", "search", "feed", "you", "upload", "charts", "messages", "notifications",
        "settings", "pages", "signin", "logout", "mobile", "tags", "terms-of-use", "jobs", "imprint", "people",
    ]
    /// Tabs of someone's profile; all of them play that person's tracks.
    static let profileTabs: Set = ["tracks", "popular-tracks", "albums", "sets", "reposts", "likes", "following", "followers"]

    /// A SoundCloud address inside free text (a pasted share message may contain more words).
    public static func find(in text: String) -> String? {
        text.firstMatch(of: /(?i)https?:\/\/(?:www\.|m\.|on\.)?(?:soundcloud\.com|snd\.sc)\/[^\s"'<>]+/).map { String($0.output) }
    }

    /// The canonical address of a track, set or profile page, or nil for anything else. Share
    /// and tracking parameters are dropped; a private link keeps its secret token (`s-xxxx`).
    public static func canonical(_ page: URL) -> String? {
        guard ["https", "http"].contains(page.scheme?.lowercased()), let host = page.host()?.lowercased(),
              hosts.contains(host) else { return nil }
        var parts = page.pathComponents.filter { $0 != "/" }
        guard let first = parts.first?.lowercased(), !pages.contains(first) else { return nil }
        if parts.count == 2 && profileTabs.contains(parts[1].lowercased()) { parts.removeLast() }
        return "https://soundcloud.com/" + parts.map(enc).joined(separator: "/")
    }

    /// `track`, `set` or `artist`, from a canonical address.
    static func kind(of link: String) -> String {
        let parts = URL(string: link)?.pathComponents.filter { $0 != "/" } ?? []
        if parts.count == 1 { return "artist" }
        return parts.count > 2 && parts[1] == "sets" ? "set" : "track"
    }

    public static func resolve(_ address: String) async throws -> Track {
        guard var page = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw SourceError("Invalid address", status: 400)
        }
        let short = shortHosts.contains(page.host()?.lowercased() ?? "")
        if short {
            guard let target = await expand(page) else { throw missing }
            page = target
        }
        let parts = page.pathComponents.filter { $0 != "/" }
        if parts.count == 2, parts[1].lowercased() == "likes", let profile = canonical(page) {
            return try await likes(ofProfile: profile)
        }
        guard let link = canonical(page) else {
            if short { throw missing }
            guard let host = page.host()?.lowercased(), hosts.contains(host) else {
                throw SourceError("Not a SoundCloud link", status: 400)
            }
            throw SourceError("Paste a link to a SoundCloud track, set or artist", status: 400)
        }
        let o = try await oEmbed(link)
        let kind = kind(of: link)
        let artist = o.authorName ?? ""
        // oEmbed titles look like "Song by Artist".
        var title = (o.title ?? "").trimmingCharacters(in: .whitespaces)
        if !artist.isEmpty, title.hasSuffix(" by " + artist) { title.removeLast(artist.count + 4) }
        return Track(
            id: "soundcloud:" + sha1(link).prefix(16),
            source: .soundcloud,
            title: title.isEmpty ? link : title,
            artist: artist,
            album: kind == "set" && !title.isEmpty ? title : nil,
            cover: webURL(o.thumbnailUrl),
            stream: link, // played by the SoundCloud widget, never downloaded
            link: link,
            kind: kind
        )
    }

    /// Someone's likes, from their profile link or name, as one item SoundCloud's player plays
    /// song after song.
    public static func likes(of profile: String) async throws -> Track {
        let text = profile.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = find(in: text) ?? "https://soundcloud.com/" + text.trimmingCharacters(in: CharacterSet(charactersIn: "@/"))
        guard var page = URL(string: address) else { throw SourceError("Invalid address", status: 400) }
        if shortHosts.contains(page.host()?.lowercased() ?? "") {
            guard let target = await expand(page) else { throw missing }
            page = target
        }
        guard let link = canonical(page), kind(of: link) == "artist" else {
            throw SourceError("Enter your SoundCloud profile link or name", status: 400)
        }
        return try await likes(ofProfile: link)
    }

    /// The player plays a profile's address as that person's own tracks; their likes are
    /// the user's favorites in SoundCloud's API form, with the user's number from oEmbed.
    static func likes(ofProfile link: String) async throws -> Track {
        let o = try await oEmbed(link)
        guard let stream = o.html.flatMap(likesStream(embed:)) else { throw missing }
        return Track(
            id: "soundcloud:" + sha1(stream).prefix(16),
            source: .soundcloud,
            title: "Likes",
            artist: o.authorName,
            cover: webURL(o.thumbnailUrl),
            stream: stream,
            link: link + "/likes",
            kind: "likes"
        )
    }

    /// The likes address for the user in an oEmbed player snippet.
    static func likesStream(embed html: String) -> String? {
        html.firstMatch(of: /api\.soundcloud\.com%2Fusers%2F(\d+)/).map { "https://api.soundcloud.com/users/\($0.1)/favorites" }
    }

    static let missing = SourceError("This SoundCloud link doesn't exist or is private", status: 404)

    static func oEmbed(_ link: String) async throws -> OEmbed {
        do {
            return try await HTTP.get(url("https://soundcloud.com/oembed?format=json&url=\(enc(link))"))
        } catch let e as SourceError where e.status == 404 || e.status == 403 {
            throw missing
        } catch {
            throw SourceError("SoundCloud is not responding", status: 502)
        }
    }

    /// Where a short link leads (nil when it leads nowhere).
    static func expand(_ short: URL) async -> URL? {
        var request = URLRequest(url: short, timeoutInterval: 8)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await HTTP.session.data(for: request),
              let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else { return nil }
        return http.url
    }

    struct OEmbed: Decodable {
        let title: String?
        let authorName: String?
        let thumbnailUrl: String?
        let html: String?
    }
}
