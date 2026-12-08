import Foundation

/// radio-browser.info: an open database of over 40,000 internet radio stations.
public enum RadioBrowser {
    /// Several mirrors; when one is down the next one is asked.
    static let hosts = ["de1.api.radio-browser.info", "fi1.api.radio-browser.info", "de2.api.radio-browser.info", "nl1.api.radio-browser.info", "all.api.radio-browser.info"]

    public static let tags = ["electronic", "house", "techno", "chillout", "lounge", "jazz", "pop", "rock", "classical", "hits", "80s", "90s", "folk", "news"]

    /// Countries offered as chips on the Radio screen (ISO codes).
    public static let countries = ["BA", "HR", "RS", "ME", "SI", "MK"]

    public static func search(name: String = "", tag: String = "", country: String = "", limit: Int = 60) async throws -> [Track] {
        var q = "hidebroken=true&order=clickcount&reverse=true&limit=\(limit)"
        if !name.isEmpty { q += "&name=" + enc(name) }
        if !tag.isEmpty { q += "&tag=" + enc(tag) }
        if !country.isEmpty { q += "&countrycode=" + enc(country) }
        return try await get("/json/stations/search?" + q)
    }

    public static func top(limit: Int = 60) async throws -> [Track] {
        try await get("/json/stations/topclick/\(limit)?hidebroken=true")
    }

    /// Tells the database the station was played (this drives its popularity ranking).
    public static func click(_ track: Track) {
        guard track.sourceKind == .radio else { return }
        let uuid = track.sourceID
        Task.detached(priority: .background) {
            _ = try? await request("/json/url/" + enc(uuid), as: LossyList<Station>.self)
        }
    }

    static func get(_ pathAndQuery: String) async throws -> [Track] {
        try await request(pathAndQuery, as: LossyList<Station>.self).items.compactMap(\.track)
    }

    static func request<T: Decodable>(_ pathAndQuery: String, as type: T.Type) async throws -> T {
        var last: any Error = SourceError("The radio database isn't responding")
        for host in hosts {
            do { return try await HTTP.get(url("https://\(host)\(pathAndQuery)"), as: T.self, timeout: 8) }
            catch { last = error }
        }
        throw last
    }

    struct Station: Decodable {
        let stationuuid: String
        let name: String
        let url: String?
        let urlResolved: String?
        let homepage: String?
        let favicon: String?
        let tags: String?
        let country: String?
        let codec: String?
        let bitrate: Int?

        var track: Track? {
            guard let stream = urlResolved.nonEmpty ?? url.nonEmpty else { return nil }
            let tagList = (tags ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let place = [country.nonEmpty, tagList.isEmpty ? nil : tagList.prefix(2).joined(separator: ", ")].compactMap(\.self)
            let format = codec.nonEmpty.map { c in (bitrate ?? 0) > 0 ? "\(c) \(bitrate!) kbps" : c }
            return Track(
                id: "radio:" + stationuuid,
                source: .radio,
                title: name.trimmingCharacters(in: .whitespacesAndNewlines),
                artist: place.isEmpty ? "Internet radio" : place.joined(separator: " / "),
                album: format,
                cover: favicon.nonEmpty,
                stream: "/api/stream/radio?sid=\(enc(stationuuid))&u=\(enc(stream))",
                genre: tagList.first,
                link: webURL(homepage),
                live: true
            )
        }
    }
}

/// Featured stations on the Radio screen: listener-supported stations without ads, picked by
/// hand (the same list as `lib/stations.ts`).
public enum FeaturedStations {
    private struct Station {
        let uuid, title, url, cover, link, place, genre, format: String
    }

    private static let list = [
        Station(uuid: "9617a958-0601-11e8-ae97-52543be04c81", title: "Radio Paradise", url: "https://stream.radioparadise.com/aac-320",
                cover: "https://radioparadise.com/apple-touch-icon.png", link: "https://radioparadise.com", place: "United States", genre: "eclectic", format: "AAC 320 kbps"),
        Station(uuid: "d88c0d24-adb2-11e9-88f4-52543be04c81", title: "Radio Paradise Mellow", url: "https://stream.radioparadise.com/mellow-320",
                cover: "https://radioparadise.com/apple-touch-icon.png", link: "https://radioparadise.com", place: "United States", genre: "mellow", format: "AAC 320 kbps"),
        Station(uuid: "961e6cac-0601-11e8-ae97-52543be04c81", title: "NTS Radio 1", url: "https://stream-relay-geo.ntslive.net/stream",
                cover: "https://www.nts.live/apple-touch-icon.png", link: "https://www.nts.live", place: "United Kingdom", genre: "underground", format: "MP3 256 kbps"),
        Station(uuid: "9634ab94-0601-11e8-ae97-52543be04c81", title: "NTS Radio 2", url: "https://stream-relay-geo.ntslive.net/stream2",
                cover: "https://www.nts.live/apple-touch-icon.png", link: "https://www.nts.live", place: "United Kingdom", genre: "underground", format: "MP3 256 kbps"),
        Station(uuid: "7b6aca3d-dfa3-47dd-9f57-820b04c3f339", title: "FIP", url: "https://icecast.radiofrance.fr/fip-hifi.aac",
                cover: "https://thumb.wikimedia.org/wikipedia/commons/thumb/1/16/FIP_logo_2021.svg/330px-FIP_logo_2021.svg.png",
                link: "https://www.radiofrance.fr/fip", place: "France", genre: "eclectic", format: "AAC 192 kbps"),
        Station(uuid: "dd02972f-8d91-449d-8d64-bd636a4a9ed0", title: "KEXP", url: "https://kexp.streamguys1.com/kexp160.aac",
                cover: "https://www.kexp.org/apple-touch-icon.png", link: "https://www.kexp.org", place: "United States", genre: "indie", format: "AAC 160 kbps"),
        Station(uuid: "766a0b33-3936-458b-ab92-db8500dccaf9", title: "Radio Swiss Jazz", url: "https://stream.srg-ssr.ch/srgssr/rsj/aac/192",
                cover: "https://www.radioswissjazz.ch/social-media/rsj-web.png", link: "https://www.radioswissjazz.ch", place: "Switzerland", genre: "jazz", format: "AAC 192 kbps"),
    ]

    public static let all: [Track] = list.map { s in
        Track(id: "radio:" + s.uuid, source: .radio, title: s.title, artist: "\(s.place) / \(s.genre)", album: s.format,
              cover: s.cover, stream: "/api/stream/radio?sid=\(enc(s.uuid))&u=\(enc(s.url))", genre: s.genre, link: s.link, live: true)
    }
}
