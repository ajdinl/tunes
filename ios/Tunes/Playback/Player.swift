import AVFoundation
import Observation
import SwiftUI
import TunesKit

/// Where the queue came from ("Playing from …").
struct PlayContext: Codable, Hashable {
    var label: String
}

/// The play queue and playback: shuffle and repeat, history, the sleep timer and the saved
/// queue. The same rules as the web app's `player.ts`; the system side (audio session, lock
/// screen, CarPlay) is in `Player+System.swift`.
@Observable
final class Player {
    enum RepeatMode: String, Codable {
        case off, all, one
        var next: RepeatMode {
            switch self {
            case .off: .all
            case .all: .one
            case .one: .off
            }
        }
    }

    enum SleepTimer: Equatable {
        case endOfTrack
        case at(Date)
    }

    private(set) var queue: [Track] = [] { didSet { followBuffer() } }
    private(set) var index = -1 { didSet { followBuffer() } }
    private(set) var context: PlayContext?
    /// Playing, or waiting for data to play.
    private(set) var isPlaying = false
    private(set) var isLoading = false
    private(set) var time: Double = 0
    private(set) var loadedDuration: Double = 0
    /// What a radio station says is on air (ICY StreamTitle), or the song playing inside a
    /// SoundCloud set.
    private(set) var streamTitle: String?
    /// The songs inside the SoundCloud set, profile or likes that plays, and the one playing.
    private(set) var setSongs: [WidgetPlayer.Song] = []
    private(set) var setSongIndex = 0
    private(set) var shuffle: Bool
    private(set) var repeatMode: RepeatMode
    private(set) var sleep: SleepTimer?
    /// The app's own volume, 0…1 (the Mac's player bar; the iPhone uses its buttons).
    var volume: Double = UserDefaults.standard.object(forKey: Keys.volume) as? Double ?? 1 {
        didSet {
            av.volume = Float(volume)
            for widget in widgets { widget.volume = volume }
            UserDefaults.standard.set(volume, forKey: Keys.volume)
        }
    }
    /// A message for the user, shown as a toast.
    var message: String?

    var track: Track? { queue.indices.contains(index) ? queue[index] : nil }

    var duration: Double {
        if loadedDuration.isFinite && loadedDuration > 0 { return loadedDuration }
        return track?.isLive == true ? .infinity : track?.duration ?? 0
    }

    var canSeek: Bool { track?.isLive == false && duration.isFinite && duration > 0 }

    /// The song playing inside a SoundCloud set, profile or likes, once it is known.
    var setSong: WidgetPlayer.Song? {
        setSongs.indices.contains(setSongIndex) && !setSongs[setSongIndex].title.isEmpty ? setSongs[setSongIndex] : nil
    }

    /// The cover to show: the song playing inside a set or likes, else the track's own.
    var cover: String? { setSong?.cover ?? track?.cover }

    /// The embedded player the current track plays in (Mixcloud, SoundCloud), nil for `av`.
    private var currentWidget: WidgetPlayer? { track.flatMap(widget(for:)) }

    private func widget(for track: Track) -> WidgetPlayer? {
        switch track.sourceKind {
        case .mixcloud: mixcloud
        case .soundcloud: soundcloud
        default: nil
        }
    }

    /// Tracks this app can play (files on a computer can't).
    static func canPlay(_ track: Track) -> Bool {
        track.sourceKind != .local
    }
    var upNext: ArraySlice<Track> { queue.indices.contains(index + 1) ? queue[(index + 1)...] : [] }

    @ObservationIgnored let av = AVPlayer()
    /// Mixcloud shows and SoundCloud links play in the services' own players instead of `av`.
    @ObservationIgnored let mixcloud = WidgetPlayer(.mixcloud)
    @ObservationIgnored let soundcloud = WidgetPlayer(.soundcloud)
    var widgets: [WidgetPlayer] { [mixcloud, soundcloud] }
    /// The widget that has a track loaded, which track, and the load its events belong to
    /// (nothing after a restart until Play).
    @ObservationIgnored private var loadedWidget: WidgetPlayer?
    @ObservationIgnored private var widgetTrackID: String?
    @ObservationIgnored private var widgetSeq = 0
    @ObservationIgnored let library: Library
    @ObservationIgnored let downloads: Downloads
    @ObservationIgnored let buffer: Buffer
    /// Whether the current track plays from the network (so a kept copy can take over in a stall).
    @ObservationIgnored private var streaming = false
    @ObservationIgnored private var stallCheck: Task<Void, Never>?
    @ObservationIgnored var observers = ItemObservers()
    @ObservationIgnored let nowPlaying = NowPlaying()
    @ObservationIgnored var statusObservation: NSKeyValueObservation?
    @ObservationIgnored var interruptionObserver: (any NSObjectProtocol)?
    @ObservationIgnored var routeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var unshuffled: [Track]?
    @ObservationIgnored private var loadSeq = 0
    /// Seconds really heard of the current track (seeking doesn't count).
    @ObservationIgnored private var listened: Double = 0
    @ObservationIgnored private var logged = false
    @ObservationIgnored private var lastTime: Double = 0
    @ObservationIgnored private var errors = 0
    @ObservationIgnored private var retriedLive = false
    @ObservationIgnored private var lastPersist = Date.distantPast
    @ObservationIgnored private var fade: Task<Void, Never>?
    @ObservationIgnored private var timeObserver: Any?

    init(library: Library, downloads: Downloads, buffer: Buffer) {
        self.library = library
        self.downloads = downloads
        self.buffer = buffer
        shuffle = UserDefaults.standard.bool(forKey: Keys.shuffle)
        repeatMode = UserDefaults.standard.string(forKey: Keys.repeatMode).flatMap(RepeatMode.init(rawValue:)) ?? .off
        setUpSystem()
        // UI tests check that music plays, not that the Mac running them hears it.
        av.isMuted = UITesting.isOn
        av.volume = Float(volume)
        for widget in widgets {
            widget.volume = UITesting.isOn ? 0 : volume
            widget.onEvent = { [weak self] widget, event, seq in self?.onWidget(event, seq: seq, from: widget) }
        }
        timeObserver = av.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { @Sendable [weak self] time in
            MainActor.assumeIsolated {
                // While a widget plays, `av` only holds the lock screen with silence.
                guard let self, self.currentWidget == nil else { return }
                self.onTime(time.seconds)
            }
        }
        restore()
    }

    // MARK: - Queue

    func play(_ tracks: [Track], from start: Int = 0, shuffle: Bool? = nil, context: PlayContext? = nil) {
        guard !tracks.isEmpty else { return }
        var list = tracks
        var start = min(max(start, 0), tracks.count - 1)
        unshuffled = tracks
        if shuffle ?? self.shuffle {
            let first = list.remove(at: start)
            list = [first] + list.shuffled()
            start = 0
            setShuffle(true)
        }
        queue = list
        self.context = context
        load(start, autoplay: true)
    }

    /// Plays the list in random order.
    func playShuffled(_ tracks: [Track], context: PlayContext? = nil) {
        play(tracks, from: Int.random(in: 0..<max(tracks.count, 1)), shuffle: true, context: context)
    }

    func playNext(_ tracks: [Track]) {
        guard track != nil else { play(tracks, shuffle: false); return }
        queue.insert(contentsOf: tracks, at: index + 1)
        unshuffled?.append(contentsOf: tracks)
        message = String(localized: "Plays next")
        persist()
    }

    func addToQueue(_ tracks: [Track]) {
        guard track != nil else { play(tracks, shuffle: false); return }
        queue.append(contentsOf: tracks)
        unshuffled?.append(contentsOf: tracks)
        message = String(localized: "Added to the queue")
        persist()
    }

    func remove(at offsets: IndexSet) {
        let removable = offsets.filter { $0 != index }
        let before = removable.count(where: { $0 < index })
        queue.remove(atOffsets: IndexSet(removable))
        index -= before
        persist()
    }

    func move(from source: IndexSet, to destination: Int) {
        let current = track
        queue.move(fromOffsets: source, toOffset: destination)
        if let current, let i = queue.firstIndex(of: current) { index = i }
        persist()
    }

    func clearUpNext() {
        guard queue.indices.contains(index) else { return }
        queue.removeSubrange((index + 1)...)
        persist()
    }

    func jump(to i: Int) {
        guard queue.indices.contains(i) else { return }
        load(i, autoplay: true)
    }

    func toggleShuffle() {
        setShuffle(!shuffle)
        guard let current = track else { return }
        if shuffle {
            unshuffled = queue
            var rest = queue
            rest.remove(at: index)
            queue = [current] + rest.shuffled()
            index = 0
        } else if let original = unshuffled {
            queue = original
            index = queue.firstIndex(of: current) ?? 0
        }
        persist()
    }

    func cycleRepeat() {
        repeatMode = repeatMode.next
        UserDefaults.standard.set(repeatMode.rawValue, forKey: Keys.repeatMode)
    }

    private func setShuffle(_ on: Bool) {
        shuffle = on
        UserDefaults.standard.set(on, forKey: Keys.shuffle)
    }

    // MARK: - Playback

    /// `song`: inside a SoundCloud set or likes, the song to continue at.
    func load(_ i: Int, autoplay: Bool, at start: Double = 0, song: Int = 0) {
        stopFade()
        index = i
        guard let track else { return }
        loadSeq += 1
        listened = 0
        logged = false
        retriedLive = false
        lastTime = start
        time = start
        loadedDuration = 0
        streamTitle = nil
        setSongs = []
        setSongIndex = song
        if let widget = widget(for: track) {
            av.replaceCurrentItem(with: nil)
            observers.reset()
            if loadedWidget !== widget { loadedWidget?.stop() }
            isLoading = autoplay
            if autoplay { startAudio() }
            widgetSeq = widget.load(track.stream ?? "", autoplay: autoplay, at: start, song: song, track: track)
            loadedWidget = widget
            widgetTrackID = track.id
            finishLoad(track)
            return
        }
        if let loadedWidget {
            loadedWidget.stop()
            self.loadedWidget = nil
            widgetTrackID = nil
        }
        // A downloaded or buffered copy plays without a connection.
        let kept = downloads.file(for: track) ?? buffer.file(for: track)
        guard let url = kept ?? Media.streamURL(track), Self.canPlay(track) else {
            av.replaceCurrentItem(with: nil)
            observers.reset()
            fail(track)
            return
        }
        streaming = kept == nil
        let item = AVPlayerItem(url: url)
        watch(item, seq: loadSeq)
        av.replaceCurrentItem(with: item)
        if start > 0 && !track.isLive {
            av.seek(to: CMTime(seconds: start, preferredTimescale: 600))
        }
        if autoplay {
            startAudio()
            if track.sourceKind == .radio { RadioBrowser.click(track) }
        }
        finishLoad(track)
    }

    private func finishLoad(_ track: Track) {
        nowPlaying.loadArtwork(track.cover) { [weak self] in self?.updateNowPlaying() }
        updateNowPlaying()
        persist()
    }

    func toggle() {
        if isPlaying { pause() } else { resume() }
    }

    func resume() {
        guard let track else {
            // Nothing in the queue yet: the favorites, in random order.
            let favorites = library.data.favoriteTracks.filter(Self.canPlay)
            if !favorites.isEmpty { playShuffled(favorites, context: PlayContext(label: String(localized: "Favorites"))) }
            return
        }
        stopFade()
        if let widget = currentWidget {
            // The silence that held the lock screen makes way.
            av.replaceCurrentItem(with: nil)
            if loadedWidget === widget && widgetTrackID == track.id {
                startAudio()
                widget.play()
            } else {
                load(index, autoplay: true, at: time, song: setSongIndex)
            }
            return
        }
        // After a pause a station starts again live instead of playing a stale buffer,
        // and a restored station has no item yet.
        if track.isLive || av.currentItem == nil {
            load(index, autoplay: true, at: track.isLive ? 0 : time)
        } else {
            startAudio()
        }
    }

    func pause() {
        stopFade()
        if let widget = currentWidget { widget.pause() } else { av.pause() }
        persist()
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        // Inside a set or likes, the next song there comes first.
        if !auto && setSongs.indices.contains(setSongIndex + 1) {
            playSong(at: setSongIndex + 1)
            return
        }
        if index < queue.count - 1 {
            load(index + 1, autoplay: true)
        } else if repeatMode == .all {
            if shuffle { queue.shuffle() }
            load(0, autoplay: true)
        } else if !auto {
            pause()
        }
    }

    func previous() {
        if time > 3 && canSeek { seek(to: 0); return }
        if setSongIndex > 0 && setSongs.indices.contains(setSongIndex - 1) {
            playSong(at: setSongIndex - 1)
            return
        }
        if index > 0 { load(index - 1, autoplay: true) }
        else if repeatMode == .all && !queue.isEmpty { load(queue.count - 1, autoplay: true) }
        else { seek(to: 0) }
    }

    func seek(to seconds: Double) {
        guard canSeek else { return }
        let target = max(0, min(seconds, duration - 0.25))
        time = target
        lastTime = target
        if let widget = currentWidget {
            widget.seek(to: target)
            updateNowPlaying()
            return
        }
        av.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { @Sendable [weak self] _ in
            Task { @MainActor in self?.updateNowPlaying() }
        }
    }

    /// Plays another song inside the SoundCloud set, profile or likes that plays.
    func playSong(at song: Int) {
        guard setSongs.indices.contains(song), let widget = currentWidget else { return }
        av.replaceCurrentItem(with: nil)
        // The widget's page was lost meanwhile: the list loads again at that song.
        guard widget === loadedWidget, widgetTrackID == track?.id else {
            load(index, autoplay: true, song: song)
            return
        }
        startAudio()
        widget.skip(to: song)
        // Shown right away; the widget confirms once the song plays.
        setSongIndex = song
        time = 0
        lastTime = 0
        loadedDuration = setSongs[song].duration
        showSetSong(from: widget)
    }

    /// The song playing inside a set or likes becomes the title, and its cover the cover,
    /// in the app and on the lock screen.
    private func showSetSong(from widget: WidgetPlayer) {
        guard let track, let song = setSong else { return }
        let title = song.artist.isEmpty || song.artist == track.artist ? song.title : "\(song.artist) – \(song.title)"
        streamTitle = title
        widget.describe(title: title, artist: track.title, cover: cover)
        nowPlaying.loadArtwork(cover) { [weak self] in self?.updateNowPlaying() }
        updateNowPlaying()
    }

    // MARK: - Sleep timer

    func setSleep(_ timer: SleepTimer?) {
        sleep = timer
    }

    func setSleep(minutes: Int) {
        sleep = .at(.now.addingTimeInterval(Double(minutes) * 60))
    }

    /// The music fades out over a few seconds, then pauses.
    private func fadeOutAndStop() {
        sleep = nil
        // An embedded player's volume can't be faded smoothly from here.
        if currentWidget != nil { pause(); return }
        fade?.cancel()
        fade = Task {
            let steps = 50
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(200))
                if Task.isCancelled { return }
                av.volume = Float(1 - Double(step) / Double(steps))
            }
            av.pause()
            av.volume = 1
            persist()
        }
    }

    private func stopFade() {
        fade?.cancel()
        fade = nil
        av.volume = 1
    }

    // MARK: - Events (from Player+System)

    func onTime(_ seconds: Double) {
        guard seconds.isFinite, let track else { return }
        let step = seconds - lastTime
        if step > 0 && step < 2 && isPlaying { listened += step }
        lastTime = seconds
        time = seconds
        // History: everything that really started playing, from when it started.
        if !logged && listened > 0.5 {
            logged = true
            errors = 0
            library.change { $0.addHistory(track, at: UserData.now() - listened * 1000) }
        }
        if case .at(let date) = sleep, Date.now >= date { fadeOutAndStop() }
        if Date.now.timeIntervalSince(lastPersist) > 5 { persist() }
    }

    func onStatus(_ status: AVPlayer.TimeControlStatus) {
        guard currentWidget == nil else { return }
        let playing = status != .paused
        isLoading = status == .waitingToPlayAtSpecifiedRate
        stallCheck?.cancel()
        if isLoading && streaming { stallCheck = Task { await takeOverStall(seq: loadSeq) } }
        if playing != isPlaying {
            isPlaying = playing
            updateNowPlaying()
        }
    }

    /// The stream stopped for a few seconds (the connection dropped): if the buffer has the
    /// track by now, it goes on from the kept copy at the same second.
    private func takeOverStall(seq: Int) async {
        try? await Task.sleep(for: .seconds(3))
        guard !Task.isCancelled, seq == loadSeq, streaming, av.timeControlStatus == .waitingToPlayAtSpecifiedRate,
              let track, let file = buffer.file(for: track) else { return }
        streaming = false
        let item = AVPlayerItem(url: file)
        watch(item, seq: seq)
        av.replaceCurrentItem(with: item)
        await av.seek(to: CMTime(seconds: time, preferredTimescale: 600))
        av.play()
    }

    private func followBuffer() {
        buffer.follow(queue: queue, index: index)
    }

    func onDuration(_ seconds: Double, seq: Int) {
        guard seq == loadSeq else { return }
        loadedDuration = seconds.isFinite ? seconds : 0
        updateNowPlaying()
    }

    private func onWidget(_ event: WidgetPlayer.Event, seq: Int, from widget: WidgetPlayer) {
        guard widget === loadedWidget, seq == widgetSeq, widget === currentWidget, let track else { return }
        switch event {
        case .ready:
            break
        case .play:
            isLoading = false
            setPlaying(true)
        case .pause:
            isLoading = false
            setPlaying(false)
            persist()
            holdNowPlaying()
        case .lost:
            loadedWidget = nil
            widgetTrackID = nil
            isLoading = false
            setPlaying(false)
            holdNowPlaying()
        case .buffering:
            isLoading = true
        case .progress(let position, let length):
            if length > 0 && length != loadedDuration {
                loadedDuration = length
                updateNowPlaying()
            }
            onTime(position)
        case .ended:
            onEnded(seq: loadSeq)
        case .next:
            next()
        case .previous:
            previous()
        case .seek(let seconds):
            seek(to: seconds)
        case .songs(let songs, let at):
            // A set, profile or likes plays song after song; a single track is the song itself.
            guard track.kind != "track", songs.count > 1 else { break }
            let changed = songs.indices.contains(at) && songs[at] != setSong
            setSongs = songs
            setSongIndex = at
            if changed { showSetSong(from: widget) }
        case .error:
            isLoading = false
            setPlaying(false)
            fail(track)
        }
    }

    /// A widget plays in WebKit's process, and while it waits paused iOS may hand the lock
    /// screen and the headphones' play button to another app (or WebKit's process may be
    /// ended). A moment of silence from the app itself makes Tunes the app those belong to,
    /// with its own play, next and previous, until the widget plays again.
    private func holdNowPlaying() {
        #if os(iOS)
        guard currentWidget != nil, let silence = Silence.url else { return }
        let item = AVPlayerItem(url: silence)
        av.replaceCurrentItem(with: item)
        startAudio()
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            if av.currentItem === item { av.pause() }
            updateNowPlaying()
        }
        #endif
    }

    private func setPlaying(_ playing: Bool) {
        guard playing != isPlaying else { return }
        isPlaying = playing
        updateNowPlaying()
    }

    func onStreamTitle(_ title: String, seq: Int) {
        guard seq == loadSeq, track?.isLive == true, title != streamTitle else { return }
        streamTitle = title
        updateNowPlaying()
    }

    func onEnded(seq: Int) {
        guard seq == loadSeq else { return }
        if sleep == .endOfTrack {
            sleep = nil
            pause()
            return
        }
        if repeatMode == .one {
            if currentWidget != nil { load(index, autoplay: true); return }
            seek(to: 0)
            av.play()
            return
        }
        next(auto: true)
    }

    func onFailed(seq: Int) {
        guard seq == loadSeq, let track else { return }
        // Stations drop when the phone changes networks: try once more before giving up.
        if track.isLive && !retriedLive {
            retriedLive = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                guard seq == loadSeq, let url = Media.streamURL(track) else { return }
                let item = AVPlayerItem(url: url)
                loadSeq += 1
                watch(item, seq: loadSeq)
                av.replaceCurrentItem(with: item)
                av.play()
            }
            return
        }
        fail(track)
    }

    private func fail(_ track: Track) {
        errors += 1
        isPlaying = false
        message = track.isLive
            ? String(localized: "Station “\(track.title)” isn't broadcasting right now.")
            : String(localized: "“\(track.title)” can't be played.")
        // Skip to the next song, but don't run through a whole queue that can't play.
        guard !track.isLive, errors < 3, index < queue.count - 1 else { return }
        let seq = loadSeq
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if seq == loadSeq { next(auto: true) }
        }
    }

    // MARK: - Saved queue

    private enum Keys {
        static let queue = "tunes.queue"
        static let shuffle = "tunes.shuffle"
        static let repeatMode = "tunes.repeat"
        static let volume = "tunes.volume"
    }

    private struct Saved: Codable {
        var queue: [Track]
        var index: Int
        var time: Double
        var context: PlayContext?
        /// Inside a SoundCloud set or likes, the song playing.
        var song: Int?
    }

    func persist() {
        lastPersist = .now
        let saved = Saved(queue: Array(queue.prefix(2000)), index: index, time: track?.isLive == true ? 0 : time, context: context,
                          song: setSongs.isEmpty ? nil : setSongIndex)
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: Keys.queue)
    }

    /// The queue from last time, ready to continue where it stopped (without playing).
    private func restore() {
        guard let raw = UserDefaults.standard.data(forKey: Keys.queue),
              let saved = try? JSONDecoder().decode(Saved.self, from: raw),
              saved.queue.indices.contains(saved.index) else { return }
        queue = saved.queue
        context = saved.context
        let track = saved.queue[saved.index]
        if track.isLive || widget(for: track) != nil {
            // Stations and embedded players start only on Play.
            index = saved.index
            time = track.isLive ? 0 : saved.time
            setSongIndex = saved.song ?? 0
            nowPlaying.loadArtwork(track.cover) { [weak self] in self?.updateNowPlaying() }
            updateNowPlaying()
        } else {
            load(saved.index, autoplay: false, at: saved.time)
        }
    }
}
