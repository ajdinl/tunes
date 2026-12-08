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
        _player = State(initialValue: Player(library: library, downloads: downloads, buffer: Buffer(downloads: downloads)))
    }

    var body: some Scene {
        #if os(iOS)
        WindowGroup {
            RootView().modifier(shared)
        }
        .onChange(of: scenePhase) { _, phase in
            // The app may be stopped any time once it is in the background.
            if phase != .active { save() }
        }
        #else
        // One window: music keeps playing when it is closed, and the menu bar has the controls.
        Window("Tunes", id: "main") {
            RootView()
                .modifier(shared)
                .frame(minWidth: 760, minHeight: 520)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in save() }
        }
        .defaultSize(width: 1100, height: 760)
        .commands { PlaybackCommands(player: player) }

        MenuBarExtra("Tunes", systemImage: player.isPlaying ? "music.note" : "music.note.list") {
            MenuBarPlayer().modifier(shared)
        }
        .menuBarExtraStyle(.window)

        Settings {
            NavigationStack { SettingsView() }
                .modifier(shared)
                .frame(width: 520, height: 640)
        }
        #endif
    }

    /// The app's state and look, for every window.
    private var shared: SharedState {
        SharedState(library: library, player: player, downloads: downloads, router: router, appearance: appearance)
    }

    private func save() {
        library.saveNow()
        player.persist()
    }
}

private struct SharedState: ViewModifier {
    let library: Library
    let player: Player
    let downloads: Downloads
    let router: Router
    let appearance: Appearance

    func body(content: Content) -> some View {
        content
            .environment(library)
            .environment(player)
            .environment(downloads)
            .environment(router)
            .environment(appearance)
            .tint(appearance.accentColor)
            .preferredColorScheme(appearance.colorScheme)
    }
}

/// UI tests launch the app with `-UITests`: endless animations are left out, since the test
/// runner waits for the screen to settle before every step.
enum UITesting {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-UITests")
}
