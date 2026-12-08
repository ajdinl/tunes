import SwiftUI
import TunesKit

/// Saved stations, featured ones and a search over radio-browser.info.
struct RadioView: View {
    @Environment(Library.self) private var library
    @State private var name = ""
    @State private var country = ""
    @State private var tag = ""
    @State private var state: Loadable<[Track]> = .loading
    @State private var attempt = 0

    private struct Key: Equatable { let name: String; let country: String; let tag: String; let attempt: Int }

    var body: some View {
        List {
            Group {
                Text("Over 40,000 internet stations from the open radio-browser.info database")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)

                let saved = library.data.stations
                if !saved.isEmpty {
                    Section { ForEach(saved) { StationRow(station: $0) } } header: { SectionHeader("My stations") }
                }

                Section {
                    ForEach(FeaturedStations.all) { StationRow(station: $0) }
                } header: {
                    SectionHeader("Featured stations")
                }

                Section {
                    TextField("Station name", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .listRowSeparator(.hidden)
                    Chips(options: [NameChip("", "Whole world")] + RadioBrowser.countries.map { code in
                        NameChip(code, Locale.current.localizedString(forRegionCode: code) ?? code)
                    }, selection: $country)
                    Chips(options: [NameChip("", "All genres")] + RadioBrowser.tags.map { NameChip($0, $0) }, selection: $tag)
                    LoadableRows(state: state, failure: "The radio database isn't responding", retry: { attempt += 1 }) { list in
                        if list.isEmpty {
                            ContentUnavailableView("No stations for this selection.", systemImage: "radio")
                                .listRowSeparator(.hidden)
                        }
                        ForEach(list) { StationRow(station: $0) }
                    }
                } header: {
                    SectionHeader("Find a station")
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .navigationTitle("Radio")
        .task(id: Key(name: name.trimmingCharacters(in: .whitespaces), country: country, tag: tag, attempt: attempt)) {
            let (name, country, tag) = (name.trimmingCharacters(in: .whitespaces), country, tag)
            // Wait until typing pauses.
            if !name.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            let anything = !(name.isEmpty && country.isEmpty && tag.isEmpty)
            await $state.load {
                try await anything ? RadioBrowser.search(name: name, tag: tag, country: country) : RadioBrowser.top()
            }
        }
    }
}

/// All saved stations.
struct StationsScreen: View {
    @Environment(Library.self) private var library

    var body: some View {
        List {
            Group {
                if library.data.stations.isEmpty {
                    ContentUnavailableView("Tap the star on a station to keep it here.", systemImage: "star")
                        .listRowSeparator(.hidden)
                }
                ForEach(library.data.stations) { StationRow(station: $0) }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .navigationTitle("My stations")
    }
}
