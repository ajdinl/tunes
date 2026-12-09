import SwiftUI
import TunesKit

/// Searches Audius, hearthis.at, Mixcloud and radio stations at once; a category narrows it
/// down, and SoundCloud's own website searches there. A pasted Mixcloud or SoundCloud link
/// opens that show, track, set, playlist or profile instead.
struct SearchView: View {
    @State private var query = ""
    @State private var category = SearchResults.Category.all
    @State private var state: Loadable<SearchResults>?
    @State private var link: Loadable<PastedLink>?
    @State private var attempt = 0
    @Environment(Appearance.self) private var appearance

    private static let hints = ["afro house", "deep house", "amapiano", "techno set", "boiler room", "lofi", "Sarajevo radio"]

    private struct Key: Equatable { let query: String; let category: SearchResults.Category; let hidden: Set<Source>; let attempt: Int }

    /// Categories that still have a source the user didn't turn off.
    private var categories: [SearchResults.Category] {
        SearchResults.Category.allCases.filter { !$0.sources(without: appearance.hidden).isEmpty }
    }

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        List {
            Group {
                Chips(options: categories.map { Chips<SearchResults.Category>.Option(value: $0, label: LocalizedStringKey($0.name)) }, selection: $category)
                if q.isEmpty {
                    Section {
                        ForEach(Self.hints, id: \.self) { hint in
                            Button(hint, systemImage: "magnifyingglass") { query = hint }
                                .foregroundStyle(.primary)
                        }
                    } header: {
                        Text("Try")
                    } footer: {
                        Text("You can also paste a SoundCloud or Mixcloud link to a song, set, playlist or artist.")
                    }
                } else if let link {
                    LoadableRows(state: link, failure: "This link can't be opened", retry: { attempt += 1 }) { found in
                        let tracks = found.tracks
                        Section {
                            if tracks.count > 1 { PlayAllRow(tracks: tracks, context: found.name) }
                            ForEach(tracks) { TrackRow(track: $0, list: tracks, context: found.name) }
                        } header: {
                            SectionHeader(LocalizedStringKey(found.name))
                        }
                    }
                } else if let state {
                    NavigationLink(value: Route.soundcloud(query: q)) {
                        Label("Search SoundCloud for “\(q)”", systemImage: "cloud")
                    }
                    LoadableRows(state: state, retry: { attempt += 1 }) { results in
                        ResultSections(results: results, kind: category.kind, shortLists: category == .all)
                    }
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .navigationTitle("Search")
        .searchField(text: $query, prompt: "Songs, sets, artists, stations")
        .autocorrectionDisabled()
        .onChange(of: categories) { _, shown in
            if !shown.contains(category) { category = .all }
        }
        .task(id: Key(query: q, category: category, hidden: appearance.hidden, attempt: attempt)) {
            guard !q.isEmpty else { state = nil; link = nil; return }
            if let pasted = PastedLink.find(in: q) {
                state = nil
                link = .loading
                do {
                    let found = try await pasted()
                    if !Task.isCancelled { link = .loaded(found) }
                } catch {
                    if !Task.isCancelled { link = .failed(error.userMessage) }
                }
                return
            }
            link = nil
            try? await Task.sleep(for: .milliseconds(450)) // until typing pauses
            guard !Task.isCancelled else { return }
            state = .loading
            let results = await SearchResults.run(q, category: category, hidden: appearance.hidden)
            if !Task.isCancelled { state = .loaded(results) }
        }
    }
}

/// A Mixcloud show, playlist or profile, or a SoundCloud track, set or profile, pasted into
/// the search field.
struct PastedLink: Sendable {
    let name: String
    let tracks: [Track]

    /// How to open the link in this text, if there is one.
    static func find(in text: String) -> (@Sendable () async throws -> PastedLink)? {
        if let address = Mixcloud.find(in: text) {
            return {
                let found = try await Mixcloud.resolve(address)
                return PastedLink(name: found.name, tracks: found.tracks)
            }
        }
        if let address = SoundCloud.find(in: text) {
            return {
                let track = try await SoundCloud.resolve(address)
                return PastedLink(name: track.artistName.isEmpty ? "SoundCloud" : track.artistName, tracks: [track])
            }
        }
        return nil
    }
}

/// The results, one section per source. Each source fails on its own.
private struct ResultSections: View {
    let results: SearchResults
    let kind: TrackKind
    /// With every category at once, each source shows its first results and a "Show all".
    let shortLists: Bool

    var body: some View {
        if let artists = results.artists {
            Section {
                switch artists {
                case .success(let list) where !list.isEmpty: ArtistStrip(artists: list)
                case .success: EmptyRow()
                case .failure(let e): ErrorRow(source: "Audius", error: e)
                }
            } header: { SectionHeader("Artists on Audius") }
        }
        tracks("Audius", results.audius)
        tracks("hearthis.at", results.hearthis)
        tracks("Mixcloud", results.mixcloud)
        if let radio = results.radio {
            Section {
                switch radio {
                case .success(let list) where !list.isEmpty: ForEach(shortLists ? Array(list.prefix(10)) : list) { StationRow(station: $0) }
                case .success: EmptyRow()
                case .failure(let e): ErrorRow(source: "Radio", error: e)
                }
            } header: { SectionHeader("Radio stations") }
        }
    }

    @ViewBuilder
    private func tracks(_ source: String, _ result: Result<[Track], SourceError>?) -> some View {
        if let result {
            Section {
                switch result {
                case .success(let all):
                    let list = all.filter(kind.matches)
                    if list.isEmpty { EmptyRow() }
                    let top = shortLists ? Array(list.prefix(10)) : list
                    ForEach(top) { TrackRow(track: $0, list: list, context: source) }
                    if list.count > top.count {
                        NavigationLink(value: Route.tracks(TrackPage(title: source, tracks: list))) {
                            Text("Show all \(list.count)").foregroundStyle(.tint)
                        }
                    }
                case .failure(let e):
                    ErrorRow(source: source, error: e)
                }
            } header: {
                SectionHeader(LocalizedStringKey(source))
            }
        }
    }
}

private struct EmptyRow: View {
    var body: some View {
        Text("Nothing found.").foregroundStyle(.secondary).listRowSeparator(.hidden)
    }
}

private struct ErrorRow: View {
    let source: String
    let error: SourceError
    var body: some View {
        Label("\(source) isn't responding: \(error.userMessage)", systemImage: "wifi.exclamationmark")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}

/// Artists side by side, round pictures.
private struct ArtistStrip: View {
    let artists: [AudiusArtist]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(artists) { artist in
                    NavigationLink(value: Route.artist(id: artist.id)) {
                        VStack(spacing: 6) {
                            Artwork(address: artist.cover, size: 88, radius: 44)
                            Text(artist.name).font(.subheadline).lineLimit(1)
                            Text("\(artist.followers) followers").font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(width: 100)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
    }
}
