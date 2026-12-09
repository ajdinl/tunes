import Foundation
import Testing
@testable import TunesKit

@Suite struct SoundCloudLinks {
    private func canonical(_ s: String) -> String? { URL(string: s).flatMap(SoundCloud.canonical) }

    @Test func findsTheLinkInAShareMessage() {
        #expect(SoundCloud.find(in: "Listen: https://on.soundcloud.com/AbC12 via SoundCloud") == "https://on.soundcloud.com/AbC12")
        #expect(SoundCloud.find(in: "https://m.soundcloud.com/dj/set?si=1") == "https://m.soundcloud.com/dj/set?si=1")
        #expect(SoundCloud.find(in: "afro house") == nil)
    }

    @Test func keepsOnlyThePage() {
        #expect(canonical("https://m.soundcloud.com/dj-one/night-drive?si=abc&utm_source=x") == "https://soundcloud.com/dj-one/night-drive")
        #expect(canonical("https://soundcloud.com/dj-one/night-drive/s-Secret1") == "https://soundcloud.com/dj-one/night-drive/s-Secret1")
        #expect(canonical("https://soundcloud.com/dj-one/tracks") == "https://soundcloud.com/dj-one")
    }

    @Test func refusesOtherPages() {
        #expect(canonical("https://soundcloud.com/search/sounds?q=house") == nil)
        #expect(canonical("https://soundcloud.com/discover") == nil)
        #expect(canonical("https://soundcloud.com/") == nil)
        #expect(canonical("https://example.com/dj-one/night-drive") == nil)
        #expect(canonical("ftp://soundcloud.com/dj-one") == nil)
    }

    @Test func kinds() {
        #expect(SoundCloud.kind(of: "https://soundcloud.com/dj-one") == "artist")
        #expect(SoundCloud.kind(of: "https://soundcloud.com/dj-one/night-drive") == "track")
        #expect(SoundCloud.kind(of: "https://soundcloud.com/dj-one/sets/summer") == "set")
    }

    @Test func likesOfAProfile() {
        let embed = #"<iframe src="https://w.soundcloud.com/player/?visual=true&url=https%3A%2F%2Fapi.soundcloud.com%2Fusers%2F183&show_artwork=true"></iframe>"#
        #expect(SoundCloud.likesStream(embed: embed) == "https://api.soundcloud.com/users/183/favorites")
        #expect(SoundCloud.likesStream(embed: "<iframe></iframe>") == nil)
        #expect(canonical("https://soundcloud.com/dj-one/likes") == "https://soundcloud.com/dj-one")
    }

    @Test func idMatchesTheWebApp() {
        // lib/sources.ts: 'soundcloud:' + sha1(url).slice(0, 16)
        #expect(sha1("https://soundcloud.com/dj-one/night-drive").prefix(16) == "08f8d5fa5e43b1fd")
    }
}
