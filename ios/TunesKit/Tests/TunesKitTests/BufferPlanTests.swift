import Testing
@testable import TunesKit

struct BufferPlanTests {
    private func song(_ id: String, source: Source = .audius, stream: String? = nil, live: Bool = false) -> Track {
        Track(id: id, source: source, title: id, artist: "A", album: nil, duration: 200, cover: nil,
              stream: stream ?? "/api/stream/audius/\(id)", year: nil, genre: nil, link: nil, live: live,
              download: nil, artistRef: nil, kind: nil)
    }

    @Test func keepsOnlyOwnStreams() {
        #expect(BufferPlan.canKeep(song("a")))
        #expect(BufferPlan.canKeep(song("h", source: .hearthis, stream: "/api/stream/url?u=x")))
        #expect(!BufferPlan.canKeep(song("r", source: .radio, live: true)))
        #expect(!BufferPlan.canKeep(song("m", source: .mixcloud, stream: "https://www.mixcloud.com/dj/show/")))
        #expect(!BufferPlan.canKeep(song("l", source: .local, stream: "/api/stream/abc")))
    }

    @Test func windowIsTheCurrentAndTheNextOnes() {
        let queue = [song("a"), song("b"), song("m", source: .mixcloud, stream: "https://www.mixcloud.com/x/"), song("c"), song("d")]
        #expect(BufferPlan.window(queue: queue, index: 1, ahead: 2).map(\.id) == ["b", "c"])
        #expect(BufferPlan.window(queue: queue, index: 1, ahead: 3).map(\.id) == ["b", "c", "d"])
        #expect(BufferPlan.window(queue: queue, index: 3, ahead: 2).map(\.id) == ["c", "d"])
        #expect(BufferPlan.window(queue: queue, index: 9, ahead: 2).isEmpty)
    }

    @Test func expiredSongsGoButNeverTheWindow() {
        let now = 10 * BufferPlan.expiry
        let old = now - BufferPlan.expiry - 1
        let entries = [BufferPlan.Entry(id: "old", bytes: 1, used: old),
                       BufferPlan.Entry(id: "playing", bytes: 1, used: old),
                       BufferPlan.Entry(id: "fresh", bytes: 1, used: now)]
        let gone = BufferPlan.deletions(entries, window: ["playing"], limit: 100, now: now)
        #expect(gone == ["old"])
    }

    @Test func overTheLimitTheLeastRecentlyUsedGoFirst() {
        let now = BufferPlan.expiry
        let entries = [BufferPlan.Entry(id: "a", bytes: 40, used: now - 3),
                       BufferPlan.Entry(id: "b", bytes: 40, used: now - 2),
                       BufferPlan.Entry(id: "c", bytes: 40, used: now - 1)]
        #expect(BufferPlan.deletions(entries, window: [], limit: 100, now: now) == ["a"])
        #expect(BufferPlan.deletions(entries, window: ["a"], limit: 50, now: now) == ["b", "c"])
        #expect(BufferPlan.deletions(entries, window: ["a", "b", "c"], limit: 10, now: now).isEmpty)
    }
}
