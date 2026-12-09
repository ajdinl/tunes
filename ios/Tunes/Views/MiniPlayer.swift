import SwiftUI
import TunesKit

/// The player above the tab bar: cover, title, play/pause and next. Tapping opens Now Playing.
struct MiniPlayer: View {
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router
    #if os(iOS)
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    /// In the shrunk tab bar there is room for the title and play/pause only.
    private var compact: Bool { placement == .inline }
    #else
    private let compact = false
    #endif

    var body: some View {
        if let track = player.track {
            HStack(spacing: 10) {
                Artwork(address: player.cover, source: track.sourceKind, size: 32, radius: 6)
                VStack(alignment: .leading, spacing: 0) {
                    Text(player.streamTitle ?? track.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if !compact {
                        Text(player.streamTitle == nil ? track.artistName : track.title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if Platform.isMac {
                    Button("Previous", systemImage: "backward.fill") { player.previous() }
                        .labelStyle(.iconOnly)
                        .font(.system(size: 18))
                }
                PlayPauseButton(size: 20)
                if !compact {
                    Button("Next", systemImage: "forward.fill") { player.next() }
                        .labelStyle(.iconOnly)
                        .font(.system(size: 18))
                        .disabled(player.upNext.isEmpty)
                }
            }
            .padding(.horizontal, 12)
            .contentShape(.rect)
            .onTapGesture { router.showsNowPlaying = true }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mini-player")
            .accessibilityAction(named: "Open player") { router.showsNowPlaying = true }
        }
    }
}

/// Play/pause, with a spinner while the stream loads.
struct PlayPauseButton: View {
    var size: CGFloat
    @Environment(Player.self) private var player

    var body: some View {
        Button {
            player.toggle()
        } label: {
            ZStack {
                if player.isLoading {
                    ProgressView()
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: size))
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .frame(width: size * 1.8, height: size * 1.8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
    }
}
