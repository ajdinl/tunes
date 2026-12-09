import Foundation
import TunesKit

/// A Mixcloud show, playlist or profile, or a SoundCloud track, set or profile, pasted into
/// the search field.
struct PastedLink: Sendable {
    let name: String
    let tracks: [Track]

    /// How to open the link in this text, if there is one.
    static func find(in text: String) -> (@Sendable () async throws -> PastedLink)? {
        if let address = Mixcloud.find(in: text) {
            return {
                let found = try await Mixcloud.resolve(address)
                return PastedLink(name: found.name, tracks: found.tracks)
            }
        }
        if let address = SoundCloud.find(in: text) {
            return {
                let track = try await SoundCloud.resolve(address)
                return PastedLink(name: track.artistName.isEmpty ? "SoundCloud" : track.artistName, tracks: [track])
            }
        }
        return nil
    }
}

extension Player {
    /// Opens and plays the Mixcloud or SoundCloud link in `text` (dropped or pasted on the
    /// Mac); false when there is none.
    @discardableResult
    func play(link text: String) -> Bool {
        guard let open = PastedLink.find(in: text) else { return false }
        message = String(localized: "Opening the link…")
        Task {
            do {
                let found = try await open()
                play(found.tracks, context: PlayContext(label: found.name))
            } catch {
                message = error.userMessage
            }
        }
        return true
    }
}
