import SwiftUI
import TunesKit

enum AppTab: Hashable {
    case home, discover, radio, library, search
}

/// Screens pushed onto a tab's navigation stack.
enum Route: Hashable {
    case artist(id: String)
    case favorites
    case stations
    case history
    case smart(SmartPlaylist)
    case playlist(id: String)
    case downloads
    case settings
    case tracks(TrackPage)
    /// SoundCloud's website, searching for this (its home page for nothing).
    case soundcloud(query: String)
    /// The user's SoundCloud likes and the way to SoundCloud's website.
    case soundcloudLibrary
}

/// A titled list of tracks ("Show all" in Search).
struct TrackPage: Hashable {
    let title: String
    let tracks: [Track]
}

/// The selected tab, each tab's navigation path and the full-screen player.
/// Menus anywhere in the app open screens through `open(_:)`.
@Observable
final class Router {
    var tab: AppTab = .home
    var showsNowPlaying = false
    /// Songs waiting for the "New playlist" name (an empty list makes an empty playlist).
    var newPlaylist: [Track]?
    /// A short confirmation shown as a toast.
    var message: String?
    private var paths: [AppTab: [Route]] = [:]

    func path(_ tab: AppTab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    /// Shows a tab from its first screen, or with one screen open (the Mac's sidebar).
    func show(_ tab: AppTab, at route: Route? = nil) {
        self.tab = tab
        paths[tab] = route.map { [$0] } ?? []
    }

    /// Whether the current tab shows a website, which needs the whole screen.
    var showsWebsite: Bool {
        if case .soundcloud = paths[tab]?.last { true } else { false }
    }

    /// The screen open at the bottom of a tab's stack.
    func firstRoute(in tab: AppTab) -> Route? { paths[tab]?.first }

    /// Opens a screen in the current tab (closing the full-screen player first).
    func open(_ route: Route) {
        showsNowPlaying = false
        paths[tab, default: []].append(route)
    }
}
