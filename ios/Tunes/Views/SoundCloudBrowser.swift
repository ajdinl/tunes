import SwiftUI
import TunesKit
import WebKit

/// SoundCloud's own website inside the app, for finding music there (SoundCloud's search API
/// needs a paid key). On a track, set or profile page, Play hands that page to SoundCloud's
/// embedded player like a pasted link. The site and Tunes never play at the same time.
struct SoundCloudBrowser: View {
    let query: String
    @State private var page: WebPage
    @State private var opening = false
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router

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

    private let site: SiteAudio

    /// The page's track, set or profile, if it shows one.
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
                    if page.isLoading { ProgressView() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let link = playable { playBar(link) }
            }
            .animation(.snappy, value: playable)
            .task {
                site.onPlay = { [weak player] in player?.pause() }
                let search = "https://soundcloud.com/search?q=" + (query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")
                page.load(URL(string: search))
            }
    }

    private func playBar(_ link: String) -> some View {
        HStack(spacing: 12) {
            Button {
                open(link) { player.play([$0], context: PlayContext(label: "SoundCloud")) }
            } label: {
                Label("Play in Tunes", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            Menu {
                Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { open(link) { player.playNext([$0]) } }
                Button("Add to queue", systemImage: "text.line.last.and.arrowtriangle.forward") { open(link) { player.addToQueue([$0]) } }
            } label: {
                Image(systemName: "ellipsis")
                    .hitTarget()
            }
            .menuIndicator(.hidden)
            .buttonStyle(.glass)
            .accessibilityLabel("More")
        }
        .disabled(opening)
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    /// Reads the page's title and cover through oEmbed, then hands the track over.
    private func open(_ link: String, then use: @escaping (Track) -> Void) {
        opening = true
        Task {
            defer { opening = false }
            do {
                let track = try await SoundCloud.resolve(link)
                await site.pause()
                use(track)
            } catch {
                router.message = error.userMessage
            }
        }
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
