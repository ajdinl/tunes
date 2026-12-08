#if os(macOS)
import SwiftUI
import TunesKit

/// The Playback menu, with the keys Apple's own music apps use.
struct PlaybackCommands: Commands {
    let player: Player

    var body: some Commands {
        CommandMenu("Playback") {
            Button(player.isPlaying ? "Pause" : "Play") { player.toggle() }
                .keyboardShortcut("p")
                .disabled(player.track == nil)
            Button("Next") { player.next() }
                .keyboardShortcut(.rightArrow)
                .disabled(player.upNext.isEmpty)
            Button("Previous") { player.previous() }
                .keyboardShortcut(.leftArrow)
                .disabled(player.track == nil)
            Divider()
            Toggle("Shuffle", isOn: Binding(get: { player.shuffle }, set: { _ in player.toggleShuffle() }))
                .keyboardShortcut("s", modifiers: [.command, .option])
            Button("Repeat") { player.cycleRepeat() }
                .keyboardShortcut("r", modifiers: [.command, .option])
        }
    }
}

/// The small player in the menu bar: what plays, with previous, play/pause and next.
struct MenuBarPlayer: View {
    @Environment(Player.self) private var player
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let track = player.track {
                HStack(spacing: 12) {
                    Artwork(address: track.cover, source: track.sourceKind, size: 56, radius: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.streamTitle ?? track.title)
                            .font(.headline)
                            .lineLimit(2)
                        Text(player.streamTitle == nil ? track.artistName : track.title)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                HStack(spacing: 28) {
                    Button("Previous", systemImage: "backward.fill") { player.previous() }
                    PlayPauseButton(size: 26)
                    Button("Next", systemImage: "forward.fill") { player.next() }
                        .disabled(player.upNext.isEmpty)
                }
                .labelStyle(.iconOnly)
                .font(.title3)
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            } else {
                Text("Nothing is playing.")
                    .foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Button("Show Tunes") {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(width: 300)
    }
}
#endif
