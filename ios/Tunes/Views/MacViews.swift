#if os(macOS)
import SwiftUI
import TunesKit
import UniformTypeIdentifiers

/// The Mac's window, laid out like the web app on a computer: a sidebar with the sources, the
/// library and the playlists; the screens; and the player bar along the bottom.
struct MacShell: View {
    @Environment(Router.self) private var router
    @Environment(Player.self) private var player
    @Environment(Appearance.self) private var appearance

    var body: some View {
        NavigationSplitView {
            MacSidebar()
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            TabStack(tab: router.tab)
                .id(router.tab)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if player.track != nil { MacPlayerBar() }
        }
        .background(appearance.background)
        // A SoundCloud or Mixcloud link dropped on the window or pasted (⌘V outside a text
        // field) plays.
        .dropDestination(for: URL.self) { urls, _ in
            urls.contains { player.play(link: $0.absoluteString) }
        }
        .onPasteCommand(of: [.url, .plainText]) { _ in
            if let text = NSPasteboard.general.string(forType: .string) { player.play(link: text) }
        }
    }
}

/// The sidebar: Tunes, the places, the library and the playlists (Settings: the toolbar and ⌘,).
private struct MacSidebar: View {
    @Environment(Router.self) private var router
    @Environment(Library.self) private var library
    @Environment(Appearance.self) private var appearance

    private enum Item: Hashable {
        case tab(AppTab)
        case library(Route)
    }

    private var selection: Binding<Item?> {
        Binding {
            if router.tab == .library, let route = router.firstRoute(in: .library) { return .library(route) }
            return .tab(router.tab)
        } set: { item in
            switch item {
            case .tab(let tab): router.show(tab)
            case .library(let route): router.show(.library, at: route)
            case nil: break
            }
        }
    }

    var body: some View {
        List(selection: selection) {
            Section {
                row("Home", "house", .tab(.home))
                row("Search", "magnifyingglass", .tab(.search))
                row("Discover", "sparkles", .tab(.discover))
                if appearance.shows(.radio) { row("Radio", "dot.radiowaves.left.and.right", .tab(.radio)) }
            }
            Section("Library") {
                row("Favorites", "heart", .library(.favorites))
                if appearance.shows(.radio) { row("My stations", "star", .library(.stations)) }
                row("History", "clock", .library(.history))
                row("Downloads", "arrow.down.circle", .library(.downloads))
                row("SoundCloud", "cloud", .library(.soundcloudLibrary))
                ForEach(SmartPlaylist.allCases) { row(LocalizedStringKey($0.name), $0.icon, .library(.smart($0))) }
            }
            Section {
                ForEach(library.data.playlists.sorted { $0.updated > $1.updated }) { playlist in
                    Label {
                        Text(playlist.name)
                    } icon: {
                        Image(systemName: "music.note.list").foregroundStyle(.secondary)
                    }
                    .tag(Item.library(.playlist(id: playlist.id)))
                }
            } header: {
                HStack {
                    Text("Playlists")
                    Spacer()
                    Button("New playlist", systemImage: "plus") { router.newPlaylist = [] }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(appearance.panel)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 28, height: 28)
                Text("Tunes").font(.title3.bold())
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func row(_ title: LocalizedStringKey, _ icon: String, _ item: Item) -> some View {
        // Gray icons like the web app's menu (the Mac would paint them in its own blue).
        Label { Text(title) } icon: { Image(systemName: icon).foregroundStyle(.secondary) }
            .tag(item)
    }
}

/// The player along the bottom of the window: what plays on the left, the controls and the
/// position in the middle, lyrics, queue, speakers and volume on the right.
private struct MacPlayerBar: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @Environment(Appearance.self) private var appearance
    @State private var showsQueue = false
    @State private var dragging: Double?

    var body: some View {
        if let track = player.track {
            HStack(spacing: 24) {
                nowPlaying(track)
                    .frame(width: 280, alignment: .leading)
                VStack(spacing: 6) {
                    controls
                    position(track)
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                extras
                    .frame(width: 280, alignment: .trailing)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(appearance.panel)
            .overlay(alignment: .top) { Divider() }
            .sheet(isPresented: $showsQueue) { QueueView().frame(minWidth: 460, minHeight: 560) }
        }
    }

    private func nowPlaying(_ track: Track) -> some View {
        HStack(spacing: 12) {
            Button { router.showsNowPlaying = true } label: {
                Artwork(address: player.cover, source: track.sourceKind, size: 54, radius: 6)
            }
            .buttonStyle(.plain)
            .help("Open player")
            VStack(alignment: .leading, spacing: 2) {
                Text(player.streamTitle ?? track.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(player.streamTitle == nil ? track.artistName : track.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if !track.isLive {
                let favorite = library.isFavorite(track)
                Button(favorite ? "Remove from favorites" : "Add to favorites", systemImage: favorite ? "heart.fill" : "heart") {
                    library.toggleFavorite(track)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.accent(when: favorite, else: .secondary))
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 22) {
            Button("Shuffle", systemImage: "shuffle") { player.toggleShuffle() }
                .foregroundStyle(.accent(when: player.shuffle, else: .secondary))
            Button("Previous", systemImage: "backward.fill") { player.previous() }
            Button {
                player.toggle()
            } label: {
                ZStack {
                    Circle().fill(.primary).frame(width: 36, height: 36)
                    if player.isLoading {
                        ProgressView().controlSize(.small).tint(appearance.background)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .foregroundStyle(appearance.background)
                    }
                }
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Button("Next", systemImage: "forward.fill") { player.next() }
                .disabled(player.upNext.isEmpty)
            Button("Repeat", systemImage: player.repeatMode == .one ? "repeat.1" : "repeat") { player.cycleRepeat() }
                .foregroundStyle(.accent(when: player.repeatMode != .off, else: .secondary))
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.title3)
    }

    @ViewBuilder
    private func position(_ track: Track) -> some View {
        if player.canSeek {
            HStack(spacing: 8) {
                Text(Format.time(dragging ?? player.time)).frame(width: 52, alignment: .trailing)
                Slider(value: Binding(get: { dragging ?? player.time }, set: { dragging = $0 }),
                       in: 0...max(player.duration, 1)) { editing in
                    if !editing, let target = dragging {
                        player.seek(to: target)
                        dragging = nil
                    }
                }
                .controlSize(.small)
                Text(Format.time(player.duration)).frame(width: 52, alignment: .leading)
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        } else if track.isLive {
            Label("Live", systemImage: "dot.radiowaves.left.and.right")
                .font(.caption.weight(.bold))
                .textCase(.uppercase)
                .foregroundStyle(.tint)
        }
    }

    private var extras: some View {
        @Bindable var player = player
        return HStack(spacing: 14) {
            Button("Lyrics", systemImage: "quote.bubble") {
                UserDefaults.standard.set(true, forKey: "tunes.showsLyrics")
                router.showsNowPlaying = true
            }
            Button("Queue", systemImage: "list.bullet") { showsQueue = true }
            RoutePicker(accent: appearance.accentColor)
                .frame(width: 22, height: 22)
            Image(systemName: player.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .foregroundStyle(.secondary)
                .frame(width: 20)
            Slider(value: $player.volume, in: 0...1)
                .controlSize(.small)
                .frame(width: 100)
                .accessibilityLabel("Volume")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
    }
}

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
            Divider()
            Button("Play Copied Link") {
                if let text = NSPasteboard.general.string(forType: .string), !player.play(link: text) {
                    player.message = String(localized: "Copy a SoundCloud or Mixcloud link first.")
                }
            }
            .keyboardShortcut("v", modifiers: [.command, .shift])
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
                    Artwork(address: player.cover, source: track.sourceKind, size: 56, radius: 8)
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
