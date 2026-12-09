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
        shell
            .sheet(isPresented: $router.showsNowPlaying) {
                NowPlayingView()
            }
            .overlay(alignment: .top) { Toast() }
            .modifier(NewPlaylistAlert())
            .background { WidgetHost(players: player.widgets).frame(width: 2, height: 2) }
            .onChange(of: appearance.shows(.radio)) { _, shown in
                if !shown && router.tab == .radio { router.tab = .home }
            }
            .task(id: CoverKey(cover: player.track?.cover, accent: appearance.accent, background: appearance.nowBackground)) {
                await appearance.follow(cover: player.track?.cover)
            }
    }

    /// Tabs with the mini player in the tab bar on the iPhone; on the Mac a sidebar and a player
    /// bar along the bottom, like the web app on a computer.
    @ViewBuilder
    private var shell: some View {
        #if os(iOS)
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                TabStack(tab: .home)
            }
            Tab("Discover", systemImage: "sparkles", value: AppTab.discover) {
                TabStack(tab: .discover)
            }
            // Hidden rather than left out, so the tab keeps its place and comes back.
            Tab("Radio", systemImage: "dot.radiowaves.left.and.right", value: AppTab.radio) {
                TabStack(tab: .radio)
            }
            .hidden(!appearance.shows(.radio))
            Tab("Library", systemImage: "music.note.house", value: AppTab.library) {
                TabStack(tab: .library)
            }
            Tab(value: AppTab.search, role: .search) {
                TabStack(tab: .search)
            }
        }
        // UI tests look for tabs, so the bar never shrinks there.
        .tabBarMinimizeBehavior(UITesting.isOn ? .never : .onScrollDown)
        .tabViewBottomAccessory(isEnabled: player.track != nil && !router.showsWebsite) { MiniPlayer() }
        #else
        MacShell()
        #endif
    }
}

/// A tab's navigation stack, with every screen a menu can open.
struct TabStack: View {
    let tab: AppTab
    @Environment(Router.self) private var router

    var body: some View {
        NavigationStack(path: router.path(tab)) {
            root
                .themedScreen()
                .navigationDestination(for: Route.self) { RouteView(route: $0).themedScreen() }
        }
    }

    @ViewBuilder
    private var root: some View {
        switch tab {
        case .home: HomeView()
        case .discover: DiscoverView()
        case .radio: RadioView()
        case .library: LibraryView()
        case .search: SearchView()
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
        case .soundcloud(let query):
            SoundCloudBrowser(query: query)
        case .soundcloudLibrary:
            SoundCloudView()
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
