import SwiftUI
import TunesKit
import WebKit

/// SoundCloud's own website inside the app, for finding music there (SoundCloud's search API
/// needs a paid key). On a track, set or profile page a bar plays it in Tunes, and its menu
/// saves it like any song. The site and Tunes never play at the same time. Signing in on
/// the site is kept, so the user's feed and likes are a tap away.
struct SoundCloudBrowser: View {
    let query: String
    @State private var page: WebPage
    /// The page's track, set or profile, read through oEmbed once the page shows one.
    @State private var pageTrack: Track?
    @Environment(Player.self) private var player
    private let site: SiteAudio

    init(query: String) {
        self.query = query
        var config = WebPage.Configuration()
        #if os(iOS)
        config.mediaPlaybackBehavior = .allowsInlinePlayback
        #endif
        let site = SiteAudio()
        config.userContentController.add(site, name: "site")
        config.userContentController.addUserScript(WKUserScript(source: SiteAudio.script, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        let page = WebPage(configuration: config)
        site.page = page
        _page = State(initialValue: page)
        self.site = site
    }

    private var start: URL? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return URL(string: "https://soundcloud.com/discover") }
        return URL(string: "https://soundcloud.com/search?q=" + (q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""))
    }

    /// The page's track, set or profile address, if it shows one.
    private var playable: String? { page.url.flatMap(SoundCloud.canonical) }

    var body: some View {
        WebView(page)
            .webViewBackForwardNavigationGestures(.enabled)
            .navigationTitle("SoundCloud")
            .inlineTitle()
            #if os(iOS)
            // The site's own bars (cookie choice, its player) sit at the bottom of the page,
            // so the tab bar steps aside (and the mini player, see `RootView`).
            .toolbar(.hidden, for: .tabBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("SoundCloud", systemImage: "ellipsis") {
                        go("Home", "house", "https://soundcloud.com/discover")
                        go("Your feed", "list.bullet", "https://soundcloud.com/feed")
                        go("Your likes", "heart", "https://soundcloud.com/you/likes")
                        go("Sign in", "person.crop.circle", "https://soundcloud.com/signin")
                    }
                    .menuIndicator(.hidden)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let pageTrack { playBar(pageTrack) }
            }
            .animation(.snappy, value: pageTrack)
            .task {
                site.onPlay = { [weak player] in player?.pause() }
                page.load(start)
            }
            .task(id: playable) {
                pageTrack = nil
                guard let playable else { return }
                pageTrack = try? await SoundCloud.resolve(playable)
            }
    }

    private func go(_ title: LocalizedStringKey, _ icon: String, _ address: String) -> some View {
        Button { page.load(URL(string: address)) } label: { Label(title, systemImage: icon) }
    }

    private func playBar(_ track: Track) -> some View {
        HStack(spacing: 12) {
            Button {
                Task {
                    await site.pause()
                    player.play([track], context: PlayContext(label: "SoundCloud"))
                }
            } label: {
                Label("Play in Tunes", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            Menu {
                TrackMenu(track: track)
            } label: {
                Image(systemName: "ellipsis")
                    .hitTarget()
            }
            .menuIndicator(.hidden)
            .buttonStyle(.glass)
            .accessibilityLabel("More")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

/// Keeps the site and Tunes apart: the site starting to play pauses Tunes, and Tunes
/// pauses whatever the site plays before it plays a track from there.
@MainActor
private final class SiteAudio: NSObject, WKScriptMessageHandler {
    weak var page: WebPage?
    var onPlay: (() -> Void)?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        onPlay?()
    }

    func pause() async {
        _ = try? await page?.callJavaScript("window.tunesPauseSite?.()")
    }

    static let script = """
    (() => {
      const started = new Set();
      const play = HTMLMediaElement.prototype.play;
      HTMLMediaElement.prototype.play = function (...args) {
        started.add(this);
        webkit.messageHandlers.site.postMessage('play');
        return play.apply(this, args);
      };
      window.tunesPauseSite = () => started.forEach((media) => media.pause());
    })();
    """
}
