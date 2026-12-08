import SwiftUI
import TunesKit

/// Everything that played, newest first, once per day with how many times.
struct HistoryView: View {
    @Environment(Library.self) private var library
    @State private var confirmsClear = false

    private struct Day: Identifiable {
        let start: Date
        var plays: [(track: Track, count: Int)]
        var id: Date { start }
    }

    private var days: [Day] {
        let calendar = Calendar.current
        var days: [Day] = []
        var index: [String: Int] = [:]
        for play in library.data.history.reversed() {
            let start = calendar.startOfDay(for: Date(timeIntervalSince1970: play.at / 1000))
            if days.last?.start != start {
                days.append(Day(start: start, plays: []))
                index = [:]
            }
            if let i = index[play.track.id] {
                days[days.count - 1].plays[i].count += 1
            } else {
                index[play.track.id] = days[days.count - 1].plays.count
                days[days.count - 1].plays.append((play.track, 1))
            }
        }
        return days
    }

    var body: some View {
        let days = days
        List {
            Group {
                if days.isEmpty {
                    ContentUnavailableView("Nothing played yet.", systemImage: "clock")
                        .listRowSeparator(.hidden)
                }
                ForEach(days) { day in
                    let tracks = day.plays.map(\.track)
                    Section {
                        ForEach(day.plays, id: \.track.id) { play in
                            HStack {
                                if play.track.isLive { StationRow(station: play.track) }
                                else { TrackRow(track: play.track, list: tracks, context: String(localized: "History")) }
                                if play.count > 1 {
                                    Text("\(play.count)×").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text(Format.day(day.start)).font(.headline)
                    }
                }
            }
            .themedRows()
        }
        .listStyle(.plain)
        .navigationTitle("History")
        .toolbar {
            if !days.isEmpty {
                Button("Clear history", systemImage: "trash", role: .destructive) { confirmsClear = true }
            }
        }
        .confirmationDialog("Clear the whole history? Play counts are reset too.", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) { library.change { $0.clearHistory() } }
        }
    }
}
