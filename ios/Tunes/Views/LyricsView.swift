import SwiftUI
import TunesKit

/// The playing song's lyrics from LRCLIB, in place of the cover in Now Playing.
/// Synced lyrics follow the music and a tap on a line jumps there; plain lyrics just scroll.
struct LyricsView: View {
    let track: Track
    @State private var state: Loadable<Lyrics.Result?> = .loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView("Looking for lyrics…")
            case .failed(let message):
                ContentUnavailableView("Lyrics", systemImage: "wifi.exclamationmark", description: Text(message))
            case .loaded(let result?) where !result.synced.isEmpty:
                SyncedLyrics(lines: result.synced)
            case .loaded(let result?) where result.plain != nil:
                ScrollView {
                    Text(result.plain ?? "")
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 24)
                }
                .scrollIndicators(.hidden)
            case .loaded(let result?) where result.instrumental:
                ContentUnavailableView("Instrumental: this song has no lyrics.", systemImage: "pianokeys")
            case .loaded:
                ContentUnavailableView("No lyrics for “\(track.title)” in LRCLIB.", systemImage: "quote.bubble")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: track.id) { await $state.load { [track] in try await Lyrics.find(for: track) } }
    }
}

private struct SyncedLyrics: View {
    let lines: [Lyrics.Line]
    @Environment(Player.self) private var player

    /// The line being sung: the last one that has started (a little early, so it never lags).
    private var current: Int? {
        lines.lastIndex { $0.time <= player.time + 0.3 }
    }

    var body: some View {
        let current = current
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(lines.indices, id: \.self) { i in
                        Button {
                            player.seek(to: lines[i].time)
                        } label: {
                            Text(lines[i].text.isEmpty ? "♪" : lines[i].text)
                                .font(.title2.bold())
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .foregroundStyle(i == current ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                                .scaleEffect(i == current ? 1 : 0.96, anchor: .leading)
                        }
                        .buttonStyle(.plain)
                        .id(i)
                    }
                }
                .padding(.vertical, 120)
            }
            .scrollIndicators(.hidden)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                         .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .onChange(of: current, initial: true) { _, line in
                guard let line else { return }
                withAnimation(.easeInOut(duration: 0.4)) { proxy.scrollTo(line, anchor: .center) }
            }
            .animation(.easeInOut(duration: 0.25), value: current)
        }
    }
}
