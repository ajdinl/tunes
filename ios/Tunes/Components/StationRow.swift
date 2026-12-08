import SwiftUI
import TunesKit

/// A radio station in a list: tap to listen, the star saves it to My stations.
struct StationRow: View {
    let station: Track

    @Environment(Player.self) private var player
    @Environment(Library.self) private var library

    private var isCurrent: Bool { player.track?.id == station.id }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if isCurrent { player.toggle() }
                else { player.play([station], context: PlayContext(label: String(localized: "Radio"))) }
            } label: {
                HStack(spacing: 12) {
                    Artwork(address: station.cover, source: .radio, size: 48, radius: 10)
                        .background(.white.opacity(0.06), in: .rect(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isCurrent ? (player.streamTitle ?? station.title) : station.title)
                            .foregroundStyle(.accent(when: isCurrent, else: .primary))
                            .lineLimit(1)
                        Text(isCurrent && player.streamTitle != nil ? station.title : station.artistName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            let saved = library.isSavedStation(station)
            Button(saved ? "Remove from my stations" : "Save to my stations", systemImage: saved ? "star.fill" : "star") {
                library.toggleStation(station)
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(.accent(when: saved, else: .secondary))
            .buttonStyle(.borderless)
        }
        .contextMenu { TrackMenu(track: station, showsQueueActions: false) }
    }
}
