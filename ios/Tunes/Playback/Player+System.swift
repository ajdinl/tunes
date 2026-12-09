import AVFoundation
import MediaPlayer
import SwiftUI
import TunesKit

// The system side of playback: the audio session (background audio, interruptions; iPhone only),
// the lock screen, Control Center, CarPlay and the Mac's media keys (MPNowPlayingInfoCenter,
// MPRemoteCommandCenter), and the observers on the current AVPlayerItem.

extension Player {
    func setUpSystem() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        #endif

        statusObservation = av.observe(\.timeControlStatus, options: [.initial, .new]) { @Sendable [weak self] player, _ in
            let status = player.timeControlStatus
            Task { @MainActor in self?.onStatus(status) }
        }

        #if os(iOS)
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { @Sendable [weak self] note in
            // A call or an alarm ended: continue if the system says so.
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended,
                  let opts = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                  AVAudioSession.InterruptionOptions(rawValue: opts).contains(.shouldResume) else { return }
            Task { @MainActor in self?.resume() }
        }
        #endif

        #if os(iOS)
        routeObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { @Sendable [weak self] note in
            // Headphones taken off or put in their case: the music pauses, as everywhere.
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            Task { @MainActor in if self?.isPlaying == true { self?.pause() } }
        }
        #endif

        setUpRemoteCommands()
    }

    func startAudio() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        av.play()
    }

    // MARK: - Lock screen, Control Center, CarPlay

    private func setUpRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor @Sendable (Player) -> Void) {
            command.isEnabled = true
            command.addTarget { @Sendable [weak self] _ in
                Task { @MainActor in if let self { action(self) } }
                return .success
            }
        }
        on(c.playCommand) { $0.resume() }
        on(c.pauseCommand) { $0.pause() }
        on(c.togglePlayPauseCommand) { $0.toggle() }
        on(c.nextTrackCommand) { $0.next() }
        on(c.previousTrackCommand) { $0.previous() }
        c.changePlaybackPositionCommand.isEnabled = true
        c.changePlaybackPositionCommand.addTarget { @Sendable [weak self] event in
            guard let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
        // iOS shows either ±15 s or previous/next on the lock screen and in CarPlay.
        // Songs matter more than 15 seconds.
        c.skipForwardCommand.isEnabled = false
        c.skipBackwardCommand.isEnabled = false
    }

    func updateNowPlaying() {
        guard let track else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            #if os(macOS)
            MPNowPlayingInfoCenter.default().playbackState = .stopped
            #endif
            return
        }
        var info: [String: Any] = [
            // A station's current song is the title; the station becomes the artist.
            MPMediaItemPropertyTitle: streamTitle ?? track.title,
            MPMediaItemPropertyArtist: streamTitle == nil ? track.artistName : track.title,
            MPMediaItemPropertyAlbumTitle: track.album ?? "",
            MPNowPlayingInfoPropertyIsLiveStream: track.isLive,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: track.isLive ? 0 : time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if canSeek { info[MPMediaItemPropertyPlaybackDuration] = duration }
        if let artwork = nowPlaying.artwork(for: cover) { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        #if os(macOS)
        // The Mac shows the media controls and routes the media keys by this.
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
        #endif
    }

    // MARK: - The current item

    func watch(_ item: AVPlayerItem, seq: Int) {
        observers.reset()
        observers.keep(item.observe(\.status, options: [.new]) { @Sendable [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in self?.onFailed(seq: seq) }
        })
        observers.keep(item.observe(\.duration, options: [.new]) { @Sendable [weak self] item, _ in
            let seconds = item.duration.seconds
            Task { @MainActor in self?.onDuration(seconds, seq: seq) }
        })
        let center = NotificationCenter.default
        observers.keep(center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { @Sendable [weak self] _ in
            Task { @MainActor in self?.onEnded(seq: seq) }
        })
        observers.keep(center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { @Sendable [weak self] _ in
            Task { @MainActor in self?.onFailed(seq: seq) }
        })
        // Stations send the song on air as ICY metadata.
        let reader = StreamTitleReader { [weak self] title in self?.onStreamTitle(title, seq: seq) }
        let output = AVPlayerItemMetadataOutput(identifiers: nil)
        output.setDelegate(reader, queue: .main)
        item.add(output)
        observers.keep(reader)
    }
}

/// One second of silence (see `Player.holdNowPlaying`), written once.
enum Silence {
    static let url: URL? = {
        let url = URL.cachesDirectory.appending(path: "silence.wav")
        if FileManager.default.fileExists(atPath: url.path()) { return url }
        let rate: UInt32 = 8000
        var wav = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { wav.append(contentsOf: $0) } }
        wav.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + rate * 2))
        wav.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16))
        wav.append(contentsOf: Array("data".utf8)); put(UInt32(rate * 2))
        wav.append(Data(count: Int(rate * 2)))
        return (try? wav.write(to: url)) != nil ? url : nil
    }()
}

/// Observers of the current item; dropped together when another item loads.
struct ItemObservers {
    private var observations: [NSKeyValueObservation] = []
    private var notifications: [any NSObjectProtocol] = []
    private var reader: StreamTitleReader?

    mutating func keep(_ observation: NSKeyValueObservation) { observations.append(observation) }
    mutating func keep(_ token: any NSObjectProtocol) { notifications.append(token) }
    mutating func keep(_ reader: StreamTitleReader) { self.reader = reader }

    mutating func reset() {
        observations.forEach { $0.invalidate() }
        for token in notifications { NotificationCenter.default.removeObserver(token) }
        self = ItemObservers()
    }
}

/// Reads "StreamTitle" from a station's ICY metadata.
final class StreamTitleReader: NSObject, AVPlayerItemMetadataOutputPushDelegate {
    nonisolated private let onTitle: @MainActor @Sendable (String) -> Void

    init(onTitle: @escaping @MainActor @Sendable (String) -> Void) {
        self.onTitle = onTitle
    }

    nonisolated func metadataOutput(_ output: AVPlayerItemMetadataOutput, didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup], from track: AVPlayerItemTrack?) {
        let items = groups.flatMap(\.items)
        guard let item = items.first(where: { $0.identifier == .icyMetadataStreamTitle }) ?? items.first(where: { $0.commonKey == .commonKeyTitle }) else { return }
        // AVMetadataItem is immutable; it just isn't marked Sendable.
        nonisolated(unsafe) let metadata = item
        Task { @MainActor [onTitle] in
            guard let title = try? await metadata.load(.stringValue)?.trimmingCharacters(in: .whitespaces), !title.isEmpty else { return }
            onTitle(title)
        }
    }
}

/// The cover shown on the lock screen and in CarPlay.
final class NowPlaying {
    private var address: String?
    private var image: PlatformImage?
    private var task: Task<Void, Never>?

    func artwork(for cover: String?) -> MPMediaItemArtwork? {
        guard cover == address, let image else { return nil }
        return Self.artwork(image)
    }

    /// Loads a cover and calls `done` once it is there.
    func loadArtwork(_ cover: String?, then done: @escaping @MainActor () -> Void) {
        guard cover != address else { return }
        task?.cancel()
        address = cover
        image = nil
        guard let url = Media.imageURL(cover) else { return }
        task = Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled,
                  let image = PlatformImage(data: data) else { return }
            self.image = image
            done()
        }
    }

    // Built outside the main actor: MediaPlayer asks for the image on its own queue.
    nonisolated private static func artwork(_ image: PlatformImage) -> MPMediaItemArtwork {
        #if os(macOS)
        // Images are never changed once loaded (NSImage just isn't marked Sendable).
        nonisolated(unsafe) let image = image
        #endif
        return MPMediaItemArtwork(boundsSize: image.size) { @Sendable _ in image }
    }
}
