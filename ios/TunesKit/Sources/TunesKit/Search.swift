import Foundation

/// One search over every online source at once. Each source fails on its own: a slow or
/// broken one leaves the others' results in place.
public struct SearchResults: Sendable {
    public var audius: Result<[Track], SourceError>?
    public var artists: Result<[AudiusArtist], SourceError>?
    public var hearthis: Result<[Track], SourceError>?
    public var mixcloud: Result<[Track], SourceError>?
    public var radio: Result<[Track], SourceError>?

    public init() {}

    /// What to look for.
    public enum Category: String, CaseIterable, Sendable {
        case all, songs, sets, artists, radio

        public var name: String {
            switch self {
            case .all: "All"
            case .songs: "Songs"
            case .sets: "Sets & mixes"
            case .artists: "Artists"
            case .radio: "Radio stations"
            }
        }

        /// The sources this category asks (Mixcloud has only sets, Audius artists only for Artists).
        public var sources: Set<String> {
            switch self {
            case .all: ["audius", "artists", "hearthis", "mixcloud", "radio"]
            case .songs: ["audius", "hearthis"]
            case .sets: ["audius", "hearthis", "mixcloud"]
            case .artists: ["artists"]
            case .radio: ["radio"]
            }
        }

        /// The sources asked when the user turned some off in Settings (Audius off leaves out its artists too).
        public func sources(without hidden: Set<Source>) -> Set<String> {
            var out = sources.subtracting(hidden.map(\.rawValue))
            if hidden.contains(.audius) { out.remove("artists") }
            return out
        }

        public var kind: TrackKind {
            switch self {
            case .songs: .songs
            case .sets: .sets
            default: .all
            }
        }
    }

    /// Searches the category's sources in parallel, as many results as the web app asks for
    /// (sets need more: long mixes are rarer than songs).
    public static func run(_ query: String, category: Category, hidden: Set<Source> = []) async -> SearchResults {
        let sources = category.sources(without: hidden)
        let count = category == .sets ? 100 : 40
        async let audius = attempt(sources.contains("audius")) { try await Audius.search(query, limit: count) }
        async let artists = attempt(sources.contains("artists")) { try await Audius.artists(query) }
        async let hearthis = attempt(sources.contains("hearthis")) { try await Hearthis.search(query, count: count) }
        async let mixcloud = attempt(sources.contains("mixcloud")) { try await Mixcloud.search(query, count: count) }
        async let radio = attempt(sources.contains("radio")) { try await RadioBrowser.search(name: query, limit: 30) }
        var r = SearchResults()
        (r.audius, r.artists, r.hearthis, r.mixcloud, r.radio) = await (audius, artists, hearthis, mixcloud, radio)
        return r
    }

    private static func attempt<T: Sendable>(_ wanted: Bool, _ work: @Sendable () async throws -> T) async -> Result<T, SourceError>? {
        guard wanted else { return nil }
        do { return .success(try await work()) }
        catch let e as SourceError { return .failure(e) }
        catch is CancellationError { return nil }
        catch { return .failure(SourceError(error.localizedDescription)) }
    }
}
