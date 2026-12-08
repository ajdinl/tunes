import Foundation
import TunesKit

enum Format {
    /// 3:07 or 1:02:45; a dash when unknown.
    static func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "–:––" }
        let s = Int(seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%ld:%02ld:%02ld", h, m, sec) : String(format: "%ld:%02ld", m, sec)
    }

    /// 45 min or 2 h 5 min.
    static func length(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded())
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// The second line under a track: artist, and the length of long recordings.
    static func subtitle(_ track: Track) -> String {
        guard !track.isLive, let d = track.duration, d > 0 else { return track.artistName }
        let shown = d >= 10 * 60 ? length(d) : time(d)
        return track.artistName.isEmpty ? shown : "\(track.artistName) · \(shown)"
    }

    /// Today, Yesterday, a weekday this week, else the date.
    static func day(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        if let days = calendar.dateComponents([.day], from: date, to: .now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.wide)).localizedCapitalized
        }
        let thisYear = calendar.isDate(date, equalTo: .now, toGranularity: .year)
        return thisYear ? date.formatted(.dateTime.day().month(.wide)) : date.formatted(.dateTime.day().month(.wide).year())
    }

    static func greeting(at date: Date = .now) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case ..<5: String(localized: "Good night")
        case ..<11: String(localized: "Good morning")
        case ..<18: String(localized: "Good afternoon")
        default: String(localized: "Good evening")
        }
    }
}
