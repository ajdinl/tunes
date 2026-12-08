import Foundation

/// An artist on Audius.
public struct AudiusArtist: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let handle: String
    public let followers: Int
    public let trackCount: Int
    public let bio: String
    public let cover: String?
    public let link: String
}

/// Audius: independent artists who publish their own music for free listening.
public enum Audius {
    static let api = "https://api.audius.co/v1"
    static let app = "Tunes"

    public enum Period: String, Sendable, CaseIterable {
        case week, month, year, allTime
    }

    public enum ArtistSort: String, Sendable {
        case plays, date
    }

    /// Genres offered on Discover (Audius' own names).
    public static let genres = ["Electronic", "House", "Techno", "Hip-Hop/Rap", "Lo-Fi", "Alternative", "Rock", "Pop",
                                "R&B/Soul", "Jazz", "Ambient", "Classical", "Acoustic", "Experimental"]

    public static func search(_ query: String, limit: Int = 30) async throws -> [Track] {
        let d: DataList<RawTrack> = try await HTTP.get(url("\(api)/tracks/search?query=\(enc(query))&limit=\(limit)&app_name=\(app)"))
        return d.items.compactMap(\.track)
    }

    public static func trending(genre: String = "", period: Period = .week) async throws -> [Track] {
        let g = genre.isEmpty ? "" : "&genre=\(enc(genre))"
        let d: DataList<RawTrack> = try await HTTP.get(url("\(api)/tracks/trending?time=\(period.rawValue)\(g)&limit=40&app_name=\(app)"))
        return d.items.compactMap(\.track)
    }

    public static func artists(_ query: String, limit: Int = 12) async throws -> [AudiusArtist] {
        let d: DataList<RawUser> = try await HTTP.get(url("\(api)/users/search?query=\(enc(query))&limit=\(limit)&app_name=\(app)"))
        return d.items.filter { ($0.trackCount ?? 0) > 0 }.map(\.artist)
    }

    public static func artist(_ id: String, sort: ArtistSort = .plays) async throws -> (artist: AudiusArtist, tracks: [Track]) {
        async let user: Envelope<RawUser> = HTTP.get(url("\(api)/users/\(enc(id))?app_name=\(app)"))
        async let list: DataList<RawTrack> = HTTP.get(url("\(api)/users/\(enc(id))/tracks?limit=100&sort=\(sort.rawValue)&app_name=\(app)"))
        let (u, t) = try await (user, list)
        return (u.data.artist, t.items.compactMap(\.track))
    }

    // MARK: - Audius JSON (decoded with snake_case keys converted)

    struct Envelope<T: Decodable>: Decodable { let data: T }

    struct Artwork: Decodable {
        let small: String?
        let large: String?
        let mirrors: [String]?

        enum CodingKeys: String, CodingKey {
            case small = "150x150", large = "480x480", mirrors
        }

        /// Covers live on several servers; the stored address keeps the mirrors (web app format).
        var address: String? {
            guard let u = large ?? small else { return nil }
            let m = (mirrors ?? []).prefix(3).joined(separator: ",")
            return "/api/img?u=" + enc(u) + (m.isEmpty ? "" : "&m=" + enc(m))
        }
    }

    struct RawUser: Decodable {
        let id: String
        let name: String?
        let handle: String
        let followerCount: Int?
        let trackCount: Int?
        let bio: String?
        let profilePicture: Artwork?

        var artist: AudiusArtist {
            AudiusArtist(id: id, name: name.nonEmpty ?? handle, handle: handle, followers: followerCount ?? 0,
                         trackCount: trackCount ?? 0, bio: bio ?? "", cover: profilePicture?.address,
                         link: "https://audius.co/" + handle)
        }
    }

    struct RawTrack: Decodable {
        struct User: Decodable { let id: String?; let name: String?; let handle: String? }
        struct Album: Decodable { let playlistName: String? }

        let id: String
        let title: String
        let duration: Double?
        let genre: String?
        let releaseDate: String?
        let permalink: String?
        let isStreamable: Bool?
        let isStreamGated: Bool?
        let isDelete: Bool?
        let isDownloadable: Bool?
        let isDownloadGated: Bool?
        let artwork: Artwork?
        let user: User?
        let albumBacklink: Album?

        var track: Track? {
            if isStreamable == false || isStreamGated == true || isDelete == true { return nil }
            return Track(
                id: "audius:" + id,
                source: .audius,
                title: title,
                artist: user?.name.nonEmpty ?? user?.handle.nonEmpty ?? "Audius",
                album: albumBacklink?.playlistName.nonEmpty,
                duration: duration ?? 0,
                cover: artwork?.address,
                stream: "/api/stream/audius/" + id,
                year: year(from: releaseDate),
                genre: genre.nonEmpty,
                link: permalink.map { "https://audius.co" + $0 },
                // Downloads only allowed to an artist's followers count as not downloadable.
                download: isDownloadable == true && isDownloadGated != true ? "\(api)/tracks/\(id)/download?app_name=\(app)" : nil,
                artistRef: user?.id.map { "audius:" + $0 }
            )
        }
    }
}

extension Optional where Wrapped == String {
    /// nil for an empty string too.
    var nonEmpty: String? {
        guard let s = self?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }
}
