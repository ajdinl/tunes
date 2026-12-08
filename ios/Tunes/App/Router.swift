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

    /// Opens a screen in the current tab (closing the full-screen player first).
    func open(_ route: Route) {
        showsNowPlaying = false
        paths[tab, default: []].append(route)
    }
}
