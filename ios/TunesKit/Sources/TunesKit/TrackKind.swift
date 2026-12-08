import Foundation

/// Songs or long recordings (DJ sets, mixes, radio shows), the Search and Discover filter.
public enum TrackKind: String, CaseIterable, Sendable {
    case all, songs, sets

    public func matches(_ track: Track) -> Bool {
        switch self {
        case .all: true
        case .songs: !track.isSet
        case .sets: track.isSet
        }
    }
}

extension Track {
    /// A set or mix: 20+ minutes, or a title like "DJ set", "mixtape", "Boiler Room"
    /// (`isSet` in `web/src/lib/format.ts`).
    public var isSet: Bool {
        if isLive { return false }
        let d = duration ?? 0
        if d >= 20 * 60 { return true }
        let t = title
        let setWords = /(?i)\b(dj|live|full|mix|guest)[\s-]?set\b|\bset\s?#?\d|\bmixtape\b|\bmegamix\b|\bboiler room\b|\bessential mix\b|\bb2b\b|\bpodcast\b|\bepisode\b|\bradio show\b|\bcontinuous mix\b/
        if t.contains(setWords) { return d == 0 || d >= 6 * 60 }
        let trackMix = /(?i)\b(original|extended|radio|club|dub|vip|instrumental|edit|re|remix)[\s-]?mix\b/
        return t.contains(/(?i)\bmix\b/) && !t.contains(trackMix) && d >= 10 * 60
    }
}
