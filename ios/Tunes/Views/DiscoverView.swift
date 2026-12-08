import SwiftUI
import TunesKit

/// Popular on Audius, hearthis.at and Mixcloud.
struct DiscoverView: View {
    private static let sources: [Source] = [.audius, .hearthis, .mixcloud]

    @State private var picked = Source.audius
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let shown = Self.sources.filter(appearance.shows)
        let tab = shown.contains(picked) ? picked : shown.first
        // Each tab is its own list, and loads in a task on that list: a task on a list's rows
        // would start again for every row that appears.
        Group {
            switch tab {
            case .audius: AudiusPopular()
            case .hearthis: HearthisPopular()
            case .mixcloud: MixcloudPopular()
            default: ContentUnavailableView("Every source is turned off", systemImage: "music.note.slash",
                                            description: Text("Turn sources back on in Settings."))
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if shown.count > 1 {
                Picker("Source", selection: Binding(get: { tab ?? picked }, set: { picked = $0 })) {
                    ForEach(shown, id: \.self) { Text($0.name) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
        }
        .navigationTitle("Discover")
    }
}

private struct AudiusPopular: View {
    @State private var kind = TrackKind.all
    @State private var genre = ""
    @State private var period = Audius.Period.week
    @State private var state: Loadable<[Track]> = .loading
    @State private var attempt = 0

    private struct Key: Equatable { let genre: String; let period: Audius.Period; let attempt: Int }

    var body: some View {
        List {
            Group {
                Chips(options: [.init(value: .all, label: "All"), .init(value: .songs, label: "Songs"), .init(value: .sets, label: "Sets & mixes")],
                      selection: $kind)
                Chips(options: [NameChip("", "All genres")] + Audius.genres.map { NameChip($0, $0) }, selection: $genre)
                Chips(options: [.init(value: .week, label: "This week"), .init(value: .month, label: "This month"),
                                .init(value: .year, label: "This year"), .init(value: .allTime, label: "All time")],
                      selection: $period)
                LoadableRows(state: state, failure: "Audius isn't responding", retry: { attempt += 1 }) { list in
                    let shown = list.filter(kind.matches)
                    if shown.isEmpty {
                        ContentUnavailableView("No sets among the popular tracks. Try searching “set” or “mix”.", systemImage: "music.note")
                            .listRowSeparator(.hidden)
                    }
                    ForEach(shown) { TrackRow(track: $0, list: shown, context: genre.isEmpty ? "Audius" : "Audius, \(genre)") }
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .task(id: Key(genre: genre, period: period, attempt: attempt)) {
            await $state.load { [genre, period] in try await Audius.trending(genre: genre, period: period) }
        }
    }
}

private struct HearthisPopular: View {
    @State private var genre = ""
    @State private var state: Loadable<[Track]> = .loading
    @State private var attempt = 0

    private struct Key: Equatable { let genre: String; let attempt: Int }

    var body: some View {
        List {
            Group {
                Text("DJ mixes and electronic music, shared by the DJs and producers themselves.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
                Chips(options: [NameChip("", "All genres")] + Hearthis.genres.map { NameChip($0.id, $0.name) }, selection: $genre)
                LoadableRows(state: state, failure: "hearthis.at isn't responding", retry: { attempt += 1 }) { list in
                    let label = Hearthis.genres.first { $0.id == genre }.map { "hearthis.at, \($0.name)" } ?? "hearthis.at"
                    ForEach(list) { TrackRow(track: $0, list: list, context: label) }
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .task(id: Key(genre: genre, attempt: attempt)) {
            await $state.load { [genre] in try await Hearthis.popular(genre: genre) }
        }
    }
}

private struct MixcloudPopular: View {
    @State private var tag = ""
    @State private var state: Loadable<[Track]> = .loading
    @State private var attempt = 0

    private struct Key: Equatable { let tag: String; let attempt: Int }

    var body: some View {
        List {
            Group {
                Text("DJ sets and radio shows, played in Mixcloud's own player.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
                Chips(options: [NameChip("", "All genres")] + Mixcloud.tags.map { NameChip($0.id, $0.name) }, selection: $tag)
                LoadableRows(state: state, failure: "Mixcloud isn't responding", retry: { attempt += 1 }) { list in
                    let label = Mixcloud.tags.first { $0.id == tag }.map { "Mixcloud, \($0.name)" } ?? "Mixcloud"
                    ForEach(list) { TrackRow(track: $0, list: list, context: label) }
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .task(id: Key(tag: tag, attempt: attempt)) {
            await $state.load { [tag] in try await Mixcloud.popular(tag: tag) }
        }
    }
}
