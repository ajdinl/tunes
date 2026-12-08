import Foundation
import Testing
@testable import TunesKit

@Suite struct UserDataRules {
    private let song = Track(id: "audius:1", source: .audius, title: "Song", duration: 200)
    private let station = Track(id: "radio:1", source: .radio, title: "Station", live: true)

    @Test func historyCountsOncePerLength() {
        var d = UserData()
        let r1 = d.addHistory(song, at: 1_000_000)
        #expect(r1)
        let r2 = d.addHistory(song, at: 1_000_000 + 199_000)
        #expect(!r2) // reopened, not a second listen
        let r3 = d.addHistory(song, at: 1_000_000 + 201_000)
        #expect(r3)
        #expect(d.playCounts[song.id] == 2)
        #expect(d.history.count == 2)
    }

    @Test func stationsCountOncePerHalfHour() {
        var d = UserData()
        let r4 = d.addHistory(station, at: 0)
        #expect(r4)
        let r5 = d.addHistory(station, at: 29 * 60_000)
        #expect(!r5)
        let r6 = d.addHistory(station, at: 31 * 60_000)
        #expect(r6)
    }

    @Test func historyIsCapped() {
        var d = UserData()
        for i in 0..<(UserData.historyLimit + 10) {
            d.addHistory(Track(id: "t\(i)", source: .audius, title: "\(i)"), at: Double(i))
        }
        #expect(d.history.count == UserData.historyLimit)
        #expect(d.history.first?.track.id == "t10")
    }

    @Test func recentlyPlayedIsUnique() {
        var d = UserData()
        d.addHistory(song, at: 0)
        d.addHistory(station, at: 1)
        d.addHistory(song, at: 500_000)
        #expect(d.recentlyPlayed(limit: 8).map(\.id) == [song.id, station.id])
    }

    @Test func favoritesToggle() {
        var d = UserData()
        let r7 = d.toggleFavorite(song)
        #expect(r7)
        #expect(d.isFavorite(song.id))
        let r8 = d.toggleFavorite(song)
        #expect(!r8)
        #expect(d.favorites.isEmpty)
    }

    @Test func smartPlaylists() {
        var d = UserData()
        d.toggleFavorite(song, at: 0)
        d.toggleFavorite(station, at: 1)
        let now = 100 * 864e5
        #expect(d.tracks(for: .forgotten, now: now).map(\.id) == [song.id]) // never played, not a station
        d.addHistory(song, at: now - 864e5)
        #expect(d.tracks(for: .forgotten, now: now).isEmpty)
        #expect(d.tracks(for: .mostPlayed).map(\.id) == [song.id])
        #expect(d.tracks(for: .online).map(\.id) == [song.id])
    }

    @Test func playlistNames() {
        var d = UserData()
        let p = d.createPlaylist("   ")
        #expect(p.name == "New playlist")
        d.updatePlaylist(p.id) { $0.name = String(repeating: "a", count: 200); $0.tracks.append(song) }
        #expect(d.playlists[0].name.count == 120)
        #expect(d.playlists[0].tracks == [song])
    }

    @Test func readsWebAppData() throws {
        let json = #"{"version":1,"favorites":{"audius:1":{"track":{"id":"audius:1","title":"Song"},"at":5}},"history":[],"settings":{"volume":0.8}}"#
        let d = try JSONDecoder().decode(UserData.self, from: Data(json.utf8))
        #expect(d.isFavorite("audius:1"))
        #expect(d.playlists.isEmpty)
    }
}
