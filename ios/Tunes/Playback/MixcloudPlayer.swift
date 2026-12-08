import SwiftUI
import TunesKit
import WebKit

/// Mixcloud shows play only through Mixcloud's official embedded player (Widget API), so
/// this runs that player in a small web view the user never sees and drives it from Swift,
/// like `web/src/lib/mixcloud.ts` does in the browser. Unlike Safari, an app may let it
/// start without a tap inside the player.
final class MixcloudPlayer: NSObject {
    enum Event {
        case ready, play, pause, buffering, ended
        /// The lock screen's next and previous buttons.
        case next, previous
        case progress(position: Double, duration: Double)
        case error(String)
    }

    /// 0…1; applied to the show that plays and to the next ones.
    var volume: Double = 1 {
        // Before the page is there, the next `load` carries it.
        didSet { if pageLoaded { webView.evaluateJavaScript("tunes.volume(\(volume))") } }
    }

    /// Events from the widget, tagged with the `load` they belong to.
    var onEvent: ((Event, Int) -> Void)?

    let webView: WKWebView
    private var seq = 0
    private var pageLoaded = false
    private var pending: (() -> Void)?
    /// The widget's own frame, where its audio plays.
    private var widgetFrame: WKFrameInfo?
    /// What the lock screen shows for the current show.
    private var nowPlaying: [String: Any] = [:]

    override init() {
        let config = WKWebViewConfiguration()
        #if os(iOS)
        config.allowsInlineMediaPlayback = true
        #endif
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 120), configuration: config)
        super.init()
        config.userContentController.add(WeakHandler(self), name: "mixcloud")
        config.userContentController.addUserScript(WKUserScript(source: Self.widgetScript, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        webView.navigationDelegate = self
        #if os(iOS)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        #endif
        webView.loadHTMLString(Self.page, baseURL: URL(string: "https://localhost/"))
    }

    /// Loads a show (by its www.mixcloud.com address) and plays it from `at` seconds.
    /// `track` is what the lock screen shows while it plays.
    func load(_ address: String, autoplay: Bool, at: Double, track: Track) -> Int {
        seq += 1
        nowPlaying = [
            "title": track.title,
            "artist": track.artistName,
            "artwork": Media.imageURL(track.cover).map { [["src": $0.absoluteString, "sizes": "600x600"]] } ?? [],
        ]
        sendNowPlaying()
        let key = URL(string: address)?.path() ?? ""
        let call = "tunes.load(\(Self.json(key)), \(autoplay), \(at), \(seq), \(volume))"
        run { [weak self] in self?.webView.evaluateJavaScript(call) }
        return seq
    }

    func play() { run { [weak self] in self?.webView.evaluateJavaScript("tunes.play()") } }
    func pause() { run { [weak self] in self?.webView.evaluateJavaScript("tunes.pause()") } }
    func seek(to seconds: Double) { run { [weak self] in self?.webView.evaluateJavaScript("tunes.seek(\(seconds))") } }

    /// Stops the show; its later events are ignored.
    func stop() {
        seq += 1
        pause()
    }

    /// iOS shows the lock screen info of whatever plays the audio, here the widget's frame,
    /// so the show's title, DJ and cover go into that frame's Media Session.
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
        case "next": onEvent?(.next, seq)
        case "previous": onEvent?(.previous, seq)
        default: receive(body, type: type)
        }
    }

    private func receive(_ message: [String: Any], type: String) {
        guard let tag = message["seq"] as? Int, tag == seq else { return }
        let event: Event? = switch type {
        case "ready": .ready
        case "play": .play
        case "pause": .pause
        case "buffering": .buffering
        case "ended": .ended
        case "progress": .progress(position: message["position"] as? Double ?? 0, duration: message["duration"] as? Double ?? 0)
        case "error": .error(message["message"] as? String ?? "Mixcloud could not play this show")
        default: nil
        }
        if let event { onEvent?(event, tag) }
    }

    private static func json(_ s: String) -> String {
        (try? String(data: JSONEncoder().encode(s), encoding: .utf8)) ?? "\"\""
    }

    /// Runs in every frame; in the widget's frame it keeps our title, DJ and cover in the Media
    /// Session (the widget would show just "Mixcloud") and sends next/previous to the app.
    private static let widgetScript = """
    (() => {
      if (location.hostname !== 'player-widget.mixcloud.com' || !('mediaSession' in navigator)) return;
      let ours = null;
      const apply = () => {
        if (ours && navigator.mediaSession.metadata !== ours) navigator.mediaSession.metadata = ours;
      };
      window.tunesNowPlaying = (meta) => {
        try { ours = new MediaMetadata(meta); } catch (e) { ours = null; }
        apply();
      };
      const send = (type) => webkit.messageHandlers.mixcloud.postMessage({ type });
      const handle = () => {
        apply();
        for (const [action, type] of [['nexttrack', 'next'], ['previoustrack', 'previous']]) {
          try { navigator.mediaSession.setActionHandler(action, () => send(type)); } catch (e) {}
        }
      };
      document.addEventListener('play', handle, true);
      document.addEventListener('playing', apply, true);
      setInterval(apply, 2000);
      send('frame');
    })();
    """

    private static let page = """
    <!doctype html>
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <body style="margin:0;background:transparent">
    <iframe id="frame" allow="autoplay; encrypted-media" style="width:100%;height:120px;border:0"></iframe>
    <script>
    const post = (seq, type, extra = {}) => webkit.messageHandlers.mixcloud.postMessage({ seq, type, ...extra });
    const src = (key, autoplay) => 'https://player-widget.mixcloud.com/widget/iframe/?' + new URLSearchParams({
      feed: key, mini: '1', hide_cover: '1', hide_artwork: '1', autoplay: autoplay ? '1' : '0' });
    let api = null, widget = null, current = 0, startAt = 0, level = 1;
    function loadApi() {
      api ||= new Promise((resolve, reject) => {
        const s = document.createElement('script');
        s.src = 'https://widget.mixcloud.com/media/js/widgetApi.js';
        s.onload = () => window.Mixcloud?.PlayerWidget ? resolve(window.Mixcloud) : reject();
        s.onerror = () => { api = null; s.remove(); reject(); };
        document.head.append(s);
      });
      return api;
    }
    function bind(w) {
      w.events.play.on(() => {
        if (startAt) { w.seek(startAt); startAt = 0; }
        post(current, 'play');
      });
      w.events.pause.on(() => post(current, 'pause'));
      w.events.buffering.on(() => post(current, 'buffering'));
      w.events.progress.on((position, duration) => post(current, 'progress', { position: +position || 0, duration: +duration || 0 }));
      w.events.ended.on(() => post(current, 'ended'));
      w.events.error.on(() => post(current, 'error', { message: 'Mixcloud could not play this show' }));
    }
    window.tunes = {
      async load(key, autoplay, at, seq, volume) {
        current = seq;
        startAt = at > 1 ? at : 0;
        try {
          const Mixcloud = await loadApi();
          if (seq !== current) return;
          if (!widget) {
            frame.src = src(key, autoplay);
            widget = Mixcloud.PlayerWidget(frame);
            await widget.ready;
            bind(widget);
          } else {
            await widget.load(key, autoplay);
          }
          if (seq !== current) return;
          level = volume;
          if (level < 1) await widget.setVolume(level);
          post(seq, 'ready');
          if (autoplay) {
            await widget.play();
            if (!(await widget.getIsPaused())) post(seq, 'play');
          }
        } catch (e) {
          if (seq === current) post(seq, 'error', { message: 'Mixcloud player could not be loaded' });
        }
      },
      play() { widget?.play(); },
      pause() { widget?.pause(); },
      seek(t) { widget?.seek(t); },
      volume(v) { level = v; widget?.setVolume(v); },
    };
    </script>
    """
}

extension MixcloudPlayer: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageLoaded = true
        pending?()
        pending = nil
    }
}

/// WKUserContentController keeps its handlers strongly; this breaks the cycle.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: MixcloudPlayer?

    init(_ target: MixcloudPlayer) { self.target = target }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.receive(message)
    }
}

/// Puts the Mixcloud web view in the window (web views outside a window don't play),
/// tiny and see-through, behind everything.
struct MixcloudHost: ViewRepresentable {
    let player: MixcloudPlayer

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
        host.addSubview(player.webView)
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
