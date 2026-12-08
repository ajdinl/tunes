import SwiftUI
import TunesKit

@main
struct TunesApp: App {
    @State private var library: Library
    @State private var player: Player
    @State private var downloads: Downloads
    @State private var router = Router()
    @State private var appearance = Appearance()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let library = Library()
        let downloads = Downloads()
        _library = State(initialValue: library)
        _downloads = State(initialValue: downloads)
        _player = State(initialValue: Player(library: library, downloads: downloads))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(player)
                .environment(downloads)
                .environment(router)
                .environment(appearance)
                .tint(appearance.accentColor)
                .preferredColorScheme(appearance.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            // The app may be stopped any time once it is in the background.
            if phase != .active {
                library.saveNow()
                player.persist()
            }
        }
    }
}

/// UI tests launch the app with `-UITests`: endless animations are left out, since the test
/// runner waits for the screen to settle before every step.
enum UITesting {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-UITests")
}
