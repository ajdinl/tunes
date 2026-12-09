import Foundation

/// The pages that host each service's embedded player (see `WidgetPlayer.Widget`).
extension WidgetPlayer.Widget {
    /// Mixcloud's player loads a show by its key, the address's path.
    static let mixcloud = Self(frameHost: "player-widget.mixcloud.com", page: mixcloudPage) { address in
        URL(string: address)?.path() ?? ""
    }

    /// SoundCloud's player loads a track, set, profile or likes by its address; those play on
    /// inside the widget, which reports its songs and the one playing (`songs`).
    static let soundcloud = Self(frameHost: "w.soundcloud.com", page: soundcloudPage) { $0 }

    private static let mixcloudPage = """
    <!doctype html>
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <body style="margin:0;background:transparent">
    <iframe id="frame" allow="autoplay; encrypted-media" style="width:100%;height:120px;border:0"></iframe>
    <script>
    const post = (seq, type, extra = {}) => webkit.messageHandlers.widget.postMessage({ seq, type, ...extra });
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
      skip() {},
      volume(v) { level = v; widget?.setVolume(v); },
    };
    </script>
    """

    private static let soundcloudPage = """
    <!doctype html>
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <body style="margin:0;background:transparent">
    <iframe id="frame" allow="autoplay; encrypted-media" style="width:100%;height:120px;border:0"></iframe>
    <script>
    const post = (seq, type, extra = {}) => webkit.messageHandlers.widget.postMessage({ seq, type, ...extra });
    const OPTIONS = { visual: false, show_comments: false, hide_related: true, show_reposts: false, show_teaser: false,
      show_user: true, buying: false, sharing: false, download: false, single_active: true };
    const src = (url, autoplay) => 'https://w.soundcloud.com/player/?' + new URLSearchParams({
      url, auto_play: String(autoplay), ...Object.fromEntries(Object.entries(OPTIONS).map(([k, v]) => [k, String(v)])) });
    let api = null, widget = null, current = 0, startAt = 0, level = 1, autoplay = false, length = 0;
    // A set or likes continues at a later song: once that song plays, it goes to `seekAt`.
    let startSong = 0, seekSong = -1, seekAt = 0;
    function loadApi() {
      api ||= new Promise((resolve, reject) => {
        const s = document.createElement('script');
        s.src = 'https://w.soundcloud.com/player/api.js';
        s.onload = () => window.SC?.Widget ? resolve(window.SC) : reject();
        s.onerror = () => { api = null; s.remove(); reject(); };
        document.head.append(s);
      });
      return api;
    }
    const art = (s) => (s.artwork_url || s.user?.avatar_url || '').replace('-large.', '-t300x300.');
    // The songs of a set, profile or likes, and which one plays now (songs further down
    // arrive without details until the widget gets to them; the one playing has them all,
    // and its length is what the position slider needs).
    function songs() {
      const seq = current;
      widget.getSounds((list) => widget.getCurrentSoundIndex((index) => widget.getCurrentSound((sound) => widget.getDuration((ms) => {
        if (seq !== current || !Array.isArray(list)) return;
        if (sound && index in list) list[index] = sound;
        if (ms > 0) length = ms / 1000;
        else if (list[index]?.duration) length = list[index].duration / 1000;
        post(seq, 'songs', { index, songs: list.map((s) => ({
          title: s?.title || '', artist: s?.user?.username || '', duration: (s?.duration || 0) / 1000, cover: s ? art(s) : '' })) });
      }))));
    }
    function ready(seq) {
      if (seq !== current) return;
      const song = startSong;
      startSong = 0;
      if (song > 0) { seekSong = song; seekAt = startAt; startAt = 0; }
      widget.setVolume(Math.round(level * 100));
      widget.getDuration((ms) => {
        if (seq !== current) return;
        if (!length) length = ms / 1000;
        if (startAt) { widget.seekTo(startAt * 1000); startAt = 0; }
      });
      songs();
      post(seq, 'ready');
      if (song > 0) widget.skip(song);
      else if (autoplay) widget.play();
    }
    function bind(E) {
      widget.bind(E.PLAY, () => {
        post(current, 'play');
        songs();
        if (seekSong >= 0) widget.getCurrentSoundIndex((i) => {
          if (i !== seekSong) return;
          if (seekAt) widget.seekTo(seekAt * 1000);
          seekSong = -1;
          seekAt = 0;
        });
      });
      widget.bind(E.PAUSE, () => post(current, 'pause'));
      widget.bind(E.PLAY_PROGRESS, (e) => post(current, 'progress', { position: (e?.currentPosition || 0) / 1000, duration: length }));
      // Sets and profiles play on inside the widget; only the last song ends the item.
      // If the next song doesn't start by itself (in the background), it is started here.
      widget.bind(E.FINISH, () => widget.getSounds((list) => widget.getCurrentSoundIndex((i) => {
        const seq = current;
        if (!(Array.isArray(list) && list.length > 1 && i < list.length - 1)) return post(seq, 'ended');
        setTimeout(() => widget.isPaused((paused) => widget.getCurrentSoundIndex((now) => {
          if (seq === current && autoplay && paused && now === i) widget.skip(i + 1);
        })), 2500);
      })));
      widget.bind(E.ERROR, () => post(current, 'error', { message: 'SoundCloud could not play this link' }));
    }
    window.tunes = {
      async load(url, play, at, seq, volume, song) {
        current = seq;
        startAt = at > 1 ? at : 0;
        startSong = song > 0 ? song : 0;
        seekSong = -1;
        seekAt = 0;
        level = volume;
        autoplay = play;
        length = 0;
        try {
          const SC = await loadApi();
          if (seq !== current) return;
          if (!widget) {
            frame.src = src(url, play);
            widget = SC.Widget(frame);
            bind(SC.Widget.Events);
            // The first READY comes from the frame itself; later loads call back instead.
            widget.bind(SC.Widget.Events.READY, () => ready(seq));
          } else {
            widget.load(url, { ...OPTIONS, auto_play: play, callback: () => ready(seq) });
          }
        } catch (e) {
          if (seq === current) post(seq, 'error', { message: 'SoundCloud player could not be loaded' });
        }
      },
      play() { autoplay = true; widget?.play(); },
      pause() { autoplay = false; widget?.pause(); },
      seek(t) { widget?.seekTo(t * 1000); },
      skip(i) { widget?.skip(i); },
      volume(v) { level = v; widget?.setVolume(Math.round(v * 100)); },
    };
    </script>
    """
}
