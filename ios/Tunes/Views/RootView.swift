import SwiftUI
import TunesKit

struct RootView: View {
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router
    @Environment(Appearance.self) private var appearance

    /// What the cover color depends on.
    private struct CoverKey: Equatable { let cover: String?; let accent: String; let background: Appearance.NowBackground }

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                TabStack(tab: .home) { HomeView() }
            }
            Tab("Discover", systemImage: "sparkles", value: AppTab.discover) {
                TabStack(tab: .discover) { DiscoverView() }
            }
            // Hidden rather than left out, so the tab keeps its place and comes back.
            Tab("Radio", systemImage: "dot.radiowaves.left.and.right", value: AppTab.radio) {
                TabStack(tab: .radio) { RadioView() }
            }
            .hidden(!appearance.shows(.radio))
            Tab("Library", systemImage: "music.note.house", value: AppTab.library) {
                TabStack(tab: .library) { LibraryView() }
            }
            Tab(value: AppTab.search, role: .search) {
                TabStack(tab: .search) { SearchView() }
            }
        }
        .modifier(MiniPlayerPlacement(shows: player.track != nil))
        .sheet(isPresented: $router.showsNowPlaying) {
            NowPlayingView()
        }
        .overlay(alignment: .top) { Toast() }
        .modifier(NewPlaylistAlert())
        .background { MixcloudHost(player: player.mixcloud).frame(width: 2, height: 2) }
        .onChange(of: appearance.shows(.radio)) { _, shown in
            if !shown && router.tab == .radio { router.tab = .home }
        }
        .task(id: CoverKey(cover: player.track?.cover, accent: appearance.accent, background: appearance.nowBackground)) {
            await appearance.follow(cover: player.track?.cover)
        }
    }
}

/// Where the mini player sits: in the tab bar on the iPhone, along the bottom of the window on
/// the Mac (where the tabs become a sidebar).
private struct MiniPlayerPlacement: ViewModifier {
    let shows: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            // UI tests look for tabs, so the bar never shrinks there.
            .tabBarMinimizeBehavior(UITesting.isOn ? .never : .onScrollDown)
            .tabViewBottomAccessory(isEnabled: shows) { MiniPlayer() }
        #else
        content
            .tabViewStyle(.sidebarAdaptable)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if shows {
                    MiniPlayer()
                        .padding(.vertical, 10)
                        .background(.bar)
                }
            }
        #endif
    }
}

/// A tab's navigation stack, with every screen a menu can open.
private struct TabStack<Content: View>: View {
    let tab: AppTab
    @ViewBuilder let content: Content
    @Environment(Router.self) private var router

    var body: some View {
        NavigationStack(path: router.path(tab)) {
            content
                .themedScreen()
                .navigationDestination(for: Route.self) { RouteView(route: $0).themedScreen() }
        }
    }
}

private struct RouteView: View {
    let route: Route
    @Environment(Library.self) private var library

    var body: some View {
        switch route {
        case .artist(let id):
            ArtistView(id: id)
        case .favorites:
            TrackListScreen(title: String(localized: "Favorites"), tracks: library.data.favoriteTracks,
                            empty: "Tap the heart on a song or set to keep it here.")
        case .stations:
            StationsScreen()
        case .history:
            HistoryView()
        case .smart(let smart):
            TrackListScreen(title: String(localized: String.LocalizationValue(smart.name)), tracks: library.data.tracks(for: smart))
        case .tracks(let page):
            TrackListScreen(title: page.title, tracks: page.tracks)
        case .playlist(let id):
            PlaylistView(id: id)
        case .downloads:
            DownloadsView()
        case .settings:
            SettingsView()
        }
    }
}

/// Short messages ("Plays next", "Added to the playlist", a station that is off air), for a few seconds.
private struct Toast: View {
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        if let message = router.message ?? player.message {
            Text(message)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect()
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: message) {
                    try? await Task.sleep(for: .seconds(3))
                    withAnimation { clear() }
                }
                .onTapGesture { withAnimation { clear() } }
        }
    }

    private func clear() {
        router.message = nil
        player.message = nil
    }
}
