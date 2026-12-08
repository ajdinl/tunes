import Foundation

/// Turns the stored, server-shaped addresses (see `Track`) into the sources' own ones,
/// like `web/src/lib/media.ts` does for the phone-only web version.
public enum Media {
    public static func audiusStream(_ id: String) -> URL {
        url("https://api.audius.co/v1/tracks/\(enc(id))/stream?app_name=\(Audius.app)")
    }

    /// What the player should load for this track, or nil when it can't play here
    /// (files on a computer, or a missing address).
    public static func streamURL(_ track: Track) -> URL? {
        resolve(track.stream)
    }

    /// A cover or station logo.
    public static func imageURL(_ address: String?) -> URL? {
        resolve(address)
    }

    static func resolve(_ address: String?) -> URL? {
        guard let address, !address.isEmpty else { return nil }
        guard address.hasPrefix("/api/") else {
            return webURL(address).flatMap(URL.init(string:))
        }
        guard let parts = URLComponents(string: "https://tunes.invalid" + address) else { return nil }
        let query = { (name: String) in parts.queryItems?.first { $0.name == name }?.value }
        switch parts.path {
        case "/api/img", "/api/stream/url", "/api/stream/radio":
            return webURL(query("u")).flatMap(URL.init(string:))
        default:
            if let match = parts.path.wholeMatch(of: /\/api\/stream\/audius\/(\w+)/) {
                return audiusStream(String(match.1))
            }
            return nil
        }
    }
}
