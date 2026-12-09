import AVKit
import SwiftUI
import TunesKit

/// The full-screen player.
struct NowPlayingView: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Appearance.self) private var appearance
    @Environment(Router.self) private var router
    @State private var showsQueue = false
    @AppStorage("tunes.showsLyrics") private var showsLyrics = false

    var body: some View {
        if let track = player.track {
            VStack(spacing: 24) {
                if let context = player.context {
                    Text("Playing from \(context.label)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.top, 28)
                }
                if showsLyrics && !track.isLive {
                    LyricsView(track: track)
                        .transition(.opacity)
                } else {
                    Spacer(minLength: 0)
                    Artwork(address: player.cover, source: track.sourceKind, radius: 14)
                        .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                        .scaleEffect(player.isPlaying ? 1 : 0.9)
                        .animation(.spring(duration: 0.45), value: player.isPlaying)
                        .padding(.horizontal, 8)
                        .transition(.opacity)
                    Spacer(minLength: 0)
                }
                titleRow(track)
                ProgressRow()
                controls
                bottomRow(track)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .background { Backdrop(address: player.cover) }
            .animation(.easeInOut(duration: 0.25), value: showsLyrics)
            .presentationDragIndicator(.visible)
            .frame(minWidth: Platform.isMac ? 420 : nil, minHeight: Platform.isMac ? 700 : nil)
            .overlay(alignment: .topLeading) {
                // A Mac sheet has no swipe down: a close button (Esc and ⌘W work too).
                if Platform.isMac {
                    Button("Close", systemImage: "xmark") { router.showsNowPlaying = false }
                        .labelStyle(.iconOnly)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .hitTarget()
                        .buttonStyle(.plain)
                        .keyboardShortcut("w")
                        .padding(12)
                }
            }
            .sheet(isPresented: $showsQueue) { QueueView() }
        }
    }

    private func titleRow(_ track: Track) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(player.streamTitle ?? track.title)
                    .font(.title2.bold())
                    .lineLimit(2)
                Text(player.streamTitle == nil ? track.artistName : track.title)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if track.isLive {
                let saved = library.isSavedStation(track)
                Button(saved ? "Remove from my stations" : "Save to my stations", systemImage: saved ? "star.fill" : "star") {
                    library.toggleStation(track)
                }
                .labelStyle(.iconOnly)
                .font(.title2)
                .foregroundStyle(.accent(when: saved, else: .secondary))
                .hitTarget()
                .buttonStyle(.plain)
            } else {
                let favorite = library.isFavorite(track)
                Button(favorite ? "Remove from favorites" : "Add to favorites", systemImage: favorite ? "heart.fill" : "heart") {
                    library.toggleFavorite(track)
                }
                .labelStyle(.iconOnly)
                .font(.title2)
                .foregroundStyle(.accent(when: favorite, else: .secondary))
                .hitTarget()
                .buttonStyle(.plain)
                .symbolEffect(.bounce, value: favorite)
            }
        }
    }

    private var controls: some View {
        HStack {
            Button("Shuffle", systemImage: "shuffle") { player.toggleShuffle() }
                .foregroundStyle(.accent(when: player.shuffle, else: .secondary))
                .accessibilityAddTraits(player.shuffle ? .isSelected : [])
            Spacer()
            Button("Previous", systemImage: "backward.fill") { player.previous() }
                .font(.system(size: 30))
            Spacer()
            PlayPauseButton(size: 44)
            Spacer()
            Button("Next", systemImage: "forward.fill") { player.next() }
                .font(.system(size: 30))
            Spacer()
            Button("Repeat", systemImage: player.repeatMode == .one ? "repeat.1" : "repeat") { player.cycleRepeat() }
                .foregroundStyle(.accent(when: player.repeatMode != .off, else: .secondary))
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .buttonStyle(.plain)
    }

    private func bottomRow(_ track: Track) -> some View {
        HStack {
            SleepMenu()
            Spacer()
            RoutePicker(accent: appearance.accentColor)
                .frame(width: 44, height: 44)
            Spacer()
            Button("Lyrics", systemImage: showsLyrics ? "quote.bubble.fill" : "quote.bubble") { showsLyrics.toggle() }
                .foregroundStyle(.accent(when: showsLyrics, else: .secondary))
                .hitTarget()
                .disabled(track.isLive)
                .accessibilityAddTraits(showsLyrics ? .isSelected : [])
            Spacer()
            Button("Queue", systemImage: "list.bullet") { showsQueue = true }
                .hitTarget()
            Spacer()
            Menu {
                TrackMenu(track: track, showsQueueActions: false)
            } label: {
                Label("More", systemImage: "ellipsis")
                    .hitTarget()
            }
            .menuIndicator(.hidden)
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .foregroundStyle(.secondary)
        .buttonStyle(.plain)
    }
}

/// Position and length; a "Live" mark for radio.
private struct ProgressRow: View {
    @Environment(Player.self) private var player
    @State private var dragging: Double?

    var body: some View {
        if player.canSeek {
            VStack(spacing: 4) {
                Slider(value: Binding(get: { dragging ?? player.time }, set: { dragging = $0 }),
                       in: 0...max(player.duration, 1)) { editing in
                    if !editing, let target = dragging {
                        player.seek(to: target)
                        dragging = nil
                    }
                }
                HStack {
                    Text(Format.time(dragging ?? player.time))
                    Spacer()
                    Text("-" + Format.time(player.duration - (dragging ?? player.time)))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        } else if player.track?.isLive == true {
            Label("Live", systemImage: "dot.radiowaves.left.and.right")
                .font(.caption.weight(.bold))
                .textCase(.uppercase)
                .foregroundStyle(.tint)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("live")
        }
    }
}

/// Stop the music after some minutes or at the end of this song.
private struct SleepMenu: View {
    @Environment(Player.self) private var player

    var body: some View {
        Menu {
            if player.sleep != nil {
                Button("Turn off the timer", systemImage: "xmark") { player.setSleep(nil) }
            }
            ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                Button("\(minutes) min") { player.setSleep(minutes: minutes) }
            }
            if player.track?.isLive != true {
                Button("End of this song") { player.setSleep(.endOfTrack) }
            }
        } label: {
            Label("Sleep timer", systemImage: player.sleep == nil ? "moon.zzz" : "moon.zzz.fill")
                .foregroundStyle(.accent(when: player.sleep != nil, else: .secondary))
                .hitTarget()
        }
        .menuIndicator(.hidden)
    }
}

/// AirPlay and Bluetooth speakers.
struct RoutePicker: ViewRepresentable {
    let accent: Color

    #if os(iOS)
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .secondaryLabel
        view.activeTintColor = UIColor(accent)
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.activeTintColor = UIColor(accent)
    }
    #else
    func makeNSView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.isRoutePickerButtonBordered = false
        view.setRoutePickerButtonColor(.secondaryLabelColor, for: .normal)
        view.setRoutePickerButtonColor(NSColor(accent), for: .active)
        return view
    }

    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {
        nsView.setRoutePickerButtonColor(NSColor(accent), for: .active)
    }
    #endif
}

/// Behind the player, as chosen in Settings: the cover blurred, glows of its color, or the theme alone.
private struct Backdrop: View {
    let address: String?
    @Environment(Appearance.self) private var appearance

    var body: some View {
        ZStack {
            appearance.background
            switch appearance.nowBackground {
            case .cover:
                Artwork(address: address, radius: 0)
                    .scaleEffect(1.6)
                    .blur(radius: 60)
                    .opacity(appearance.isLight ? 0.35 : 0.55)
                LinearGradient(colors: [.clear, appearance.background.opacity(0.6)], startPoint: .top, endPoint: .bottom)
            case .color:
                let strength = appearance.isLight ? 0.45 : 1
                RadialGradient(colors: [appearance.glow.opacity(0.55 * strength), .clear],
                               center: UnitPoint(x: 0.15, y: 0), startRadius: 0, endRadius: 520)
                RadialGradient(colors: [appearance.glow.opacity(0.3 * strength), .clear],
                               center: .bottomTrailing, startRadius: 0, endRadius: 480)
            case .plain:
                EmptyView()
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: appearance.glow)
    }
}
