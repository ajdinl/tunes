import SwiftUI
import TunesKit

/// Greeting, then recently played, saved stations, smart playlists and what's popular on Audius,
/// in the order (and with the sections) chosen in Settings.
struct HomeView: View {
    @Environment(Library.self) private var library
    @Environment(Appearance.self) private var appearance
    @State private var popular: Loadable<[Track]> = .loading
    @State private var attempt = 0

    var body: some View {
        List {
            Group {
                Text("Free music from Audius, hearthis.at, Mixcloud and internet radio.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
                ForEach(appearance.home.filter(\.on).map(\.section)) { section($0) }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .navigationTitle(Format.greeting())
        .toolbar { SettingsButton() }
        .task(id: Key(shows: showsPopular, attempt: attempt)) {
            guard showsPopular else { return }
            await $popular.load { try await Audius.trending() }
        }
        .refreshable {
            guard showsPopular else { return }
            await $popular.load { try await Audius.trending() }
        }
    }

    private struct Key: Equatable { let shows: Bool; let attempt: Int }

    private var showsPopular: Bool {
        appearance.shows(.audius) && appearance.home.contains { $0.section == .popular && $0.on }
    }

    @ViewBuilder
    private func section(_ section: Appearance.HomeSection) -> some View {
        switch section {
        case .recent:
            let recent = library.data.recentlyPlayed(limit: 8)
            if !recent.isEmpty {
                Section {
                    ForEach(recent) { TrackRow(track: $0, list: recent, context: String(localized: "Recently played")) }
                } header: {
                    SectionHeader("Recently played", more: "Full history", route: .history)
                }
            }
        case .stations:
            let stations = library.data.stations
            if !stations.isEmpty && appearance.shows(.radio) {
                Section {
                    ForEach(stations) { StationRow(station: $0) }
                } header: {
                    SectionHeader("My stations", more: "All radio", tab: .radio)
                }
            }
        case .smart:
            let smart = SmartPlaylist.allCases.filter { !library.data.tracks(for: $0).isEmpty }
            if !smart.isEmpty {
                Section {
                    ForEach(smart) { s in
                        NavigationLink(value: Route.smart(s)) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(LocalizedStringKey(s.name))
                                    Text(LocalizedStringKey(s.about)).font(.subheadline).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: s.icon).foregroundStyle(.tint)
                            }
                        }
                    }
                } header: {
                    SectionHeader("Smart playlists")
                }
            }
        case .popular:
            if showsPopular {
                Section {
                    LoadableRows(state: popular, failure: "Audius isn't responding", retry: { attempt += 1 }) { list in
                        let top = Array(list.prefix(10))
                        ForEach(top) { TrackRow(track: $0, list: top, context: String(localized: "Audius, popular")) }
                    }
                } header: {
                    SectionHeader("Popular this week on Audius", more: "Discover more", tab: .discover)
                }
            }
        }
    }
}

/// A section title with an optional link to more.
struct SectionHeader: View {
    let title: LocalizedStringKey
    var more: LocalizedStringKey?
    var route: Route?
    var tab: AppTab?
    @Environment(Router.self) private var router

    init(_ title: LocalizedStringKey, more: LocalizedStringKey? = nil, route: Route? = nil, tab: AppTab? = nil) {
        self.title = title
        self.more = more
        self.route = route
        self.tab = tab
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.bold()).foregroundStyle(.primary)
            Spacer()
            if let more {
                Button(more) {
                    if let tab { router.tab = tab }
                    if let route { router.open(route) }
                }
                .font(.subheadline)
                .foregroundStyle(.tint)
            }
        }
        .textCase(nil)
    }
}

extension SmartPlaylist {
    var icon: String {
        switch self {
        case .mostPlayed: "chart.bar.fill"
        case .forgotten: "clock.arrow.circlepath"
        case .online: "globe"
        }
    }
}
