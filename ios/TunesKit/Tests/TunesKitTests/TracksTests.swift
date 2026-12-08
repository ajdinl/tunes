import Foundation
import Testing
@testable import TunesKit

private func decode<T: Decodable>(_ json: String, as type: T.Type = T.self) throws -> T {
    try HTTP.decoder.decode(T.self, from: Data(json.utf8))
}

@Suite struct SourceParsing {
    @Test func audiusTrack() throws {
        let raw = try decode("""
        {"data":[{"id":"Ab1","title":"Night Drive","duration":3725,"genre":"House","release_date":"2024-05-01",
          "permalink":"/dj/night-drive","is_streamable":true,"is_downloadable":true,
          "artwork":{"480x480":"https://cn1.audius/a.jpg","mirrors":["https://cn2.audius"]},
          "user":{"id":"U1","name":"DJ One","handle":"djone"}},
         {"id":"Gated","title":"x","is_stream_gated":true},
         {"broken":true}]}
        """, as: DataList<Audius.RawTrack>.self)
        let tracks = raw.items.compactMap(\.track)
        #expect(tracks.count == 1)
        let t = try #require(tracks.first)
        #expect(t.id == "audius:Ab1")
        #expect(t.stream == "/api/stream/audius/Ab1")
        #expect(t.year == 2024)
        #expect(t.artistRef == "audius:U1")
        #expect(t.link == "https://audius.co/dj/night-drive")
        #expect(t.cover == "/api/img?u=https%3A%2F%2Fcn1.audius%2Fa.jpg&m=https%3A%2F%2Fcn2.audius")
        #expect(t.download?.hasSuffix("/tracks/Ab1/download?app_name=Tunes") == true)
        #expect(t.isSet)
        #expect(Media.streamURL(t)?.absoluteString == "https://api.audius.co/v1/tracks/Ab1/stream?app_name=Tunes")
        #expect(Media.imageURL(t.cover)?.absoluteString == "https://cn1.audius/a.jpg")
    }

    @Test func hearthisNumbersAsStrings() throws {
        let tracks = try decode("""
        [{"id":"77","title":"Sunday Set","duration":"5400","release_date":"2023-01-02 10:00:00","private":"0",
          "stream_url":"https://hearthis.at/x/listen/","downloadable":"1","download_url":"https://hearthis.at/x/download/",
          "permalink_url":"https://hearthis.at/x/","artwork_url":"javascript:alert(1)","user":{"username":"Selector"}},
         {"id":"78","title":"Private","stream_url":"https://hearthis.at/y/","private":"1"}]
        """, as: Hearthis.Answer.self).tracks.compactMap(\.track)
        #expect(tracks.count == 1)
        #expect(tracks[0].duration == 5400)
        #expect(tracks[0].year == 2023)
        #expect(tracks[0].cover == nil) // not a web address
        #expect(tracks[0].download == "https://hearthis.at/x/download/")
        #expect(Media.streamURL(tracks[0])?.absoluteString == "https://hearthis.at/x/listen/")
    }

    @Test func hearthisEmptyAnswerIsFalse() throws {
        #expect(try decode("false", as: Hearthis.Answer.self).tracks.isEmpty)
    }

    @Test func radioStation() throws {
        let stations = try decode("""
        [{"stationuuid":"u-1","name":" Radio X ","url":"http://x.fm/live","url_resolved":"http://x.fm/live.mp3",
          "tags":"house, techno,deep","country":"Bosnia And Herzegovina","codec":"MP3","bitrate":128,"homepage":"https://x.fm"}]
        """, as: LossyList<RadioBrowser.Station>.self).items.compactMap(\.track)
        let t = try #require(stations.first)
        #expect(t.title == "Radio X")
        #expect(t.artist == "Bosnia And Herzegovina / house, techno")
        #expect(t.album == "MP3 128 kbps")
        #expect(t.isLive)
        #expect(Media.streamURL(t)?.absoluteString == "http://x.fm/live.mp3")
    }

    @Test func mixcloudShowIdMatchesTheWebApp() throws {
        let show = try decode("""
        {"key":"/dj/sunset-mix/","url":"https://www.mixcloud.com/dj/sunset-mix/","name":"Sunset Mix","audio_length":3600,
         "pictures":{"640wx640h":"https://thumbnailer.mixcloud.com/x.jpg","extra_large":"https://e"},"user":{"name":"DJ"}}
        """, as: Mixcloud.Show.self)
        let t = try #require(show.track)
        #expect(t.id == "mixcloud:" + sha1("/dj/sunset-mix/").prefix(16))
        #expect(t.cover == "https://thumbnailer.mixcloud.com/x.jpg")
        #expect(t.stream == t.link)
    }

    @Test func mixcloudLinkInText() {
        #expect(Mixcloud.find(in: "Listen: https://www.mixcloud.com/dj/set/ now") == "https://www.mixcloud.com/dj/set/")
        #expect(Mixcloud.find(in: "no link here") == nil)
    }

    @Test func savedWebTrackDecodes() throws {
        let t = try decode(#"{"id":"radio:1","title":"","year":"1999","live":true,"extra":1}"#, as: Track.self)
        #expect(t.title == "Untitled")
        #expect(t.year == 1999)
        #expect(t.isLive)
    }

    @Test func unknownServerAddressesDontPlay() {
        #expect(Media.resolve("/api/stream/local/abc") == nil)
        #expect(Media.resolve("javascript:alert(1)") == nil)
        #expect(Media.resolve("/api/stream/radio?sid=1&u=http%3A%2F%2Fa.b%2Fs") == URL(string: "http://a.b/s"))
    }
}

@Suite struct Sets {
    private func track(_ title: String, _ minutes: Double) -> Track {
        Track(id: title, source: .audius, title: title, duration: minutes * 60)
    }

    @Test func detectsSets() {
        #expect(track("Anything", 25).isSet)
        #expect(track("Boiler Room Berlin", 8).isSet)
        #expect(!track("Boiler Room Berlin", 3).isSet)
        #expect(track("Sunday mix", 12).isSet)
        #expect(!track("Song (Extended Mix)", 12).isSet)
        #expect(!track("Song", 4).isSet)
    }
}

@Suite struct LyricsMatching {
    private func hit(_ title: String, _ artist: String, _ duration: Double?) -> Lyrics.Hit {
        Lyrics.Hit(trackName: title, artistName: artist, duration: duration, syncedLyrics: nil, plainLyrics: "x", instrumental: false)
    }

    @Test func exactMatch() {
        #expect(Lyrics.sameSong(hit("Hello", "Adele", 295), artist: "Adele", title: "Hello (Remastered)", duration: 296))
        #expect(Lyrics.sameSong(hit("Señorita", "Shawn Mendes", 190), artist: "Shawn Mendes & Camila Cabello", title: "Senorita", duration: 191))
    }

    @Test func wrongArtistOrLength() {
        #expect(!Lyrics.sameSong(hit("Hello", "Lionel Richie", 295), artist: "Adele", title: "Hello", duration: 295))
        #expect(!Lyrics.sameSong(hit("Hello", "Adele", 250), artist: "Adele", title: "Hello", duration: 295))
        #expect(!Lyrics.sameSong(hit("Hello", "Adele", 295), artist: "Adele", title: "Hello", duration: 0))
    }

    @Test func parsesLRC() {
        let lines = Lyrics.parseLRC("[00:12.50]First\n[ar:Someone]\n[01:02.00][00:30.00]Twice")
        #expect(lines.map(\.time) == [12.5, 30, 62])
        #expect(lines.map(\.text) == ["First", "Twice", "Twice"])
    }
}
