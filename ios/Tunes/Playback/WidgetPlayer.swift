import SwiftUI
import TunesKit
import WebKit

/// Mixcloud shows and SoundCloud links play only through the services' official embedded
/// players (Widget API), so this runs such a player in a small web view the user never sees
/// and drives it from Swift, like `web/src/lib/mixcloud.ts` and `soundcloud.ts` do in the
/// browser. Unlike Safari, an app may let it start without a tap inside the player.
/// Each service's page is a `Widget` (`Widgets.swift`).
final class WidgetPlayer: NSObject {
    enum Event {
        case ready, play, pause, buffering, ended
        /// The lock screen's next and previous buttons.
        case next, previous
        /// The lock screen's position slider.
        case seek(Double)
        case progress(position: Double, duration: Double)
        /// The songs inside a SoundCloud set, profile or likes, and which one plays now.
        case songs([Song], index: Int)
        case error(String)
        /// iOS ended the web view's process (it may, while the app waits paused in the
        /// background); what was loaded is gone and plays again only through a new `load`.
        case lost
    }

    /// A song inside what the widget plays (empty title: not loaded yet).
    struct Song: Hashable {
        let title: String
        let artist: String
        let duration: Double
        let cover: String?
    }

    /// One service's embedded player: a page that defines `window.tunes` with
    /// `load(target, autoplay, at, seq, volume, song)`, `play()`, `pause()`, `seek(seconds)`,
    /// `skip(songIndex)` and `volume(0…1)`, and posts its events to the `widget` message handler.
    struct Widget {
        /// The host of the player's own frame, where its audio plays.
        let frameHost: String
        let page: String
        /// What `tunes.load` gets for a track's address.
        let target: (String) -> String
    }

    /// 0…1; applied to what plays and to the next loads.
    var volume: Double = 1 {
        // Before the page is there, the next `load` carries it.
        didSet { if pageLoaded { webView.evaluateJavaScript("tunes.volume(\(volume))") } }
    }

    /// Events from the widget, tagged with the `load` they belong to.
    var onEvent: ((WidgetPlayer, Event, Int) -> Void)?

    let webView: WKWebView
    private let widget: Widget
    private var seq = 0
    private var pageLoaded = false
    private var pending: (() -> Void)?
    /// The widget's own frame, where its audio plays.
    private var widgetFrame: WKFrameInfo?
    /// What the lock screen shows.
    private var nowPlaying: [String: Any] = [:]

    init(_ widget: Widget) {
        self.widget = widget
        let config = WKWebViewConfiguration()
        #if os(iOS)
        config.allowsInlineMediaPlayback = true
        #endif
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 120), configuration: config)
        super.init()
        config.userContentController.add(WeakHandler(self), name: "widget")
        config.userContentController.addUserScript(WKUserScript(
            source: Self.lockScreenScript(host: widget.frameHost), injectionTime: .atDocumentStart, forMainFrameOnly: false))
        webView.navigationDelegate = self
        #if os(iOS)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        #endif
        webView.loadHTMLString(widget.page, baseURL: URL(string: "https://localhost/"))
    }

    /// Loads a track by its address and plays it from `at` seconds (inside a set or likes,
    /// of its `song`th song). The lock screen shows `track` while it plays.
    func load(_ address: String, autoplay: Bool, at: Double, song: Int = 0, track: Track) -> Int {
        seq += 1
        describe(title: track.title, artist: track.artistName, cover: track.cover)
        let call = "tunes.load(\(Self.json(widget.target(address))), \(autoplay), \(at), \(seq), \(volume), \(song))"
        run { [weak self] in self?.webView.evaluateJavaScript(call) }
        return seq
    }

    func play() { run { [weak self] in self?.webView.evaluateJavaScript("tunes.play()") } }
    func pause() { run { [weak self] in self?.webView.evaluateJavaScript("tunes.pause()") } }
    func seek(to seconds: Double) { run { [weak self] in self?.webView.evaluateJavaScript("tunes.seek(\(seconds))") } }
    /// Plays another song inside a set, profile or likes.
    func skip(to song: Int) { run { [weak self] in self?.webView.evaluateJavaScript("tunes.skip(\(song))") } }

    /// Stops what plays; its later events are ignored.
    func stop() {
        seq += 1
        pause()
    }

    /// iOS shows the lock screen info of whatever plays the audio, here the widget's frame,
    /// so the title, artist and cover go into that frame's Media Session.
    func describe(title: String, artist: String, cover: String?) {
        nowPlaying = [
            "title": title,
            "artist": artist,
            "artwork": Media.imageURL(cover).map { [["src": $0.absoluteString, "sizes": "600x600"]] } ?? [],
        ]
        sendNowPlaying()
    }

    private func sendNowPlaying() {
        guard let widgetFrame, let data = try? JSONSerialization.data(withJSONObject: nowPlaying),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.tunesNowPlaying?.(\(json))", in: widgetFrame, in: .page)
    }

    private func run(_ call: @escaping () -> Void) {
        if pageLoaded { call() } else { pending = call }
    }

    fileprivate func receive(_ message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "frame":
            widgetFrame = message.frameInfo
            sendNowPlaying()
        case "next": onEvent?(self, .next, seq)
        case "previous": onEvent?(self, .previous, seq)
        case "seek": onEvent?(self, .seek(body["time"] as? Double ?? 0), seq)
        default: receive(body, type: type)
        }
    }

    private func receive(_ message: [String: Any], type: String) {
        guard let tag = message["seq"] as? Int, tag == seq else { return }
        let text = { (key: String) in message[key] as? String ?? "" }
        let event: Event? = switch type {
        case "ready": .ready
        case "play": .play
        case "pause": .pause
        case "buffering": .buffering
        case "ended": .ended
        case "progress": .progress(position: message["position"] as? Double ?? 0, duration: message["duration"] as? Double ?? 0)
        case "songs": .songs(Self.songs(message["songs"]), index: message["index"] as? Int ?? 0)
        case "error": .error(text("message"))
        default: nil
        }
        if let event { onEvent?(self, event, tag) }
    }

    private static func songs(_ value: Any?) -> [Song] {
        (value as? [[String: Any]] ?? []).map { song in
            Song(title: song["title"] as? String ?? "", artist: song["artist"] as? String ?? "",
                 duration: song["duration"] as? Double ?? 0, cover: (song["cover"] as? String).flatMap { $0.isEmpty ? nil : $0 })
        }
    }

    static func json(_ s: String) -> String {
        (try? String(data: JSONEncoder().encode(s), encoding: .utf8)) ?? "\"\""
    }

    /// Runs in every frame; in the widget's own frame it keeps our title, artist and cover in
    /// the Media Session (the widget would show just its service's name), and the lock
    /// screen's buttons belong to the app: next, previous and the position slider. The
    /// widget's own ±seconds buttons are refused, because iOS shows those instead of
    /// next and previous. WebKit forgets handlers set before the lock screen takes the
    /// page over (`NowPlayingManager::addSupportedCommand` drops them while it has no
    /// listener, and every new owner starts with none, which means its default ±seconds),
    /// so ours are set again once audio starts and every few seconds.
    private static func lockScreenScript(host: String) -> String {
        """
        (() => {
          if (location.hostname !== \(json(host)) || !('mediaSession' in navigator)) return;
          const session = navigator.mediaSession;
          let ours = null;
          const apply = () => {
            if (ours && session.metadata !== ours) session.metadata = ours;
          };
          window.tunesNowPlaying = (meta) => {
            try { ours = new MediaMetadata(meta); } catch (e) { ours = null; }
            apply();
          };
          const send = (type, extra = {}) => webkit.messageHandlers.widget.postMessage({ type, ...extra });
          const actions = {
            nexttrack: () => send('next'),
            previoustrack: () => send('previous'),
            seekto: (details) => send('seek', { time: +details.seekTime || 0 }),
            seekforward: null,
            seekbackward: null,
          };
          const set = MediaSession.prototype.setActionHandler;
          MediaSession.prototype.setActionHandler = function (action, handler) {
            return set.call(this, action, action in actions ? actions[action] : handler);
          };
          const register = () => {
            for (const [action, handler] of Object.entries(actions)) {
              try { set.call(session, action, handler); } catch (e) {}
            }
            apply();
          };
          // The widgets play through audio elements outside the document, so their
          // events never reach it: starting one is the moment to watch.
          const play = HTMLMediaElement.prototype.play;
          HTMLMediaElement.prototype.play = function () {
            const started = play.apply(this, arguments);
            for (const delay of [300, 1500]) setTimeout(register, delay);
            return started;
          };
          register();
          document.addEventListener('playing', register, true);
          setInterval(register, 2000);
          send('frame');
        })();
        """
    }
}

extension WidgetPlayer: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageLoaded = true
        pending?()
        pending = nil
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        let lost = seq
        seq += 1
        pageLoaded = false
        pending = nil
        widgetFrame = nil
        webView.loadHTMLString(widget.page, baseURL: URL(string: "https://localhost/"))
        onEvent?(self, .lost, lost)
    }
}

/// WKUserContentController keeps its handlers strongly; this breaks the cycle.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WidgetPlayer?

    init(_ target: WidgetPlayer) { self.target = target }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.receive(message)
    }
}

/// Puts the widgets' web views in the window (web views outside a window don't play),
/// tiny and see-through, behind everything.
struct WidgetHost: ViewRepresentable {
    let players: [WidgetPlayer]

    private func makeHost() -> PlatformView {
        let host = PlatformView(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        #if os(iOS)
        host.clipsToBounds = true
        host.alpha = 0.02
        host.isUserInteractionEnabled = false
        host.accessibilityElementsHidden = true
        #else
        host.wantsLayer = true
        host.layer?.masksToBounds = true
        host.alphaValue = 0.02
        host.setAccessibilityElement(false)
        #endif
        for player in players { host.addSubview(player.webView) }
        return host
    }

    #if os(iOS)
    func makeUIView(context: Context) -> UIView { makeHost() }
    func updateUIView(_ uiView: UIView, context: Context) {}
    #else
    func makeNSView(context: Context) -> NSView { makeHost() }
    func updateNSView(_ nsView: NSView, context: Context) {}
    #endif
}
