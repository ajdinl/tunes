import XCTest

/// Drives the app in the simulator against the real sources, so it needs a network.
/// Screenshots go to `$TUNES_SHOTS` when it is set
/// (`TEST_RUNNER_TUNES_SHOTS=/tmp/shots xcodebuild test …`).
final class PlaybackUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testRadioStationPlays() {
        let app = launch()
        app.tabBars.buttons["Radio"].tap()
        app.staticTexts["Radio Paradise"].firstMatch.tap()
        XCTAssert(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 25), "The station should start")
        shot(app, "radio")

        openPlayer(app)
        XCTAssert(app.descendants(matching: .any)["live"].firstMatch.waitForExistence(timeout: 5), "A station shows Live instead of a position")
        shot(app, "now-playing-radio")
    }

    @MainActor
    func testAudiusSongPlaysAndProgresses() {
        let app = launch()
        app.tabBars.buttons["Home"].tap()
        let song = app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch
        XCTAssert(song.waitForExistence(timeout: 20), "Popular on Audius should load")
        shot(app, "home")
        song.tap()
        XCTAssert(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 25), "The song should start")

        openPlayer(app)
        let slider = app.sliders.firstMatch
        XCTAssert(slider.waitForExistence(timeout: 5), "A song has a position slider")
        let elapsed = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]+:[0-9]{2}$'")).firstMatch
        let moved = NSPredicate(format: "label != '0:00' AND label != '0:01'")
        expectation(for: moved, evaluatedWith: elapsed)
        waitForExpectations(timeout: 15)
        shot(app, "now-playing-song")

        app.buttons["Queue"].tap()
        XCTAssert(app.navigationBars["Queue"].waitForExistence(timeout: 5))
        shot(app, "queue")
    }

    @MainActor
    func testMixcloudShowLoads() {
        let app = launch()
        app.tabBars.buttons["Discover"].tap()
        app.buttons["Mixcloud"].firstMatch.tap()
        let show = app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch
        XCTAssert(show.waitForExistence(timeout: 25), "Popular on Mixcloud should load")
        show.tap()
        // The simulator's WebKit never gets past buffering Mixcloud's stream (on an iPhone it plays),
        // so this checks that the show is handed to Mixcloud's player; playing is checked by hand.
        let mini = app.otherElements["mini-player"].firstMatch
        XCTAssert(mini.waitForExistence(timeout: 20), "The show is loaded in Mixcloud's player")
        shot(app, "mixcloud")
    }

    @MainActor
    func testSoundCloudLinkAndWebsite() {
        let app = launch()
        app.tabBars.buttons["Search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 5), "The search field shows")
        field.tap()
        field.typeText("Listen: https://soundcloud.com/forss/flickermood?si=x\n")
        let song = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Flickermood'")).firstMatch
        XCTAssert(song.waitForExistence(timeout: 20), "The pasted link is read through oEmbed")
        song.tap()
        openPlayer(app)
        let elapsed = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]+:[0-9]{2}$'")).firstMatch
        let moved = NSPredicate(format: "label != '0:00' AND label != '0:01'")
        expectation(for: moved, evaluatedWith: elapsed)
        waitForExpectations(timeout: 30)
        shot(app, "soundcloud-link")
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        top.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssert(app.buttons["Shuffle"].waitForNonExistence(timeout: 5), "Now Playing closes")

        field.buttons.firstMatch.tap() // clear
        field.tap()
        field.typeText("afro house\n")
        let website = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Search SoundCloud'")).firstMatch
        XCTAssert(website.waitForExistence(timeout: 10), "Search offers SoundCloud's website")
        website.tap()
        XCTAssert(app.webViews.firstMatch.waitForExistence(timeout: 20), "SoundCloud's website opens")
        // SoundCloud asks about cookies first; its buttons must not hide behind the player.
        let reject = app.webViews.buttons["Reject all"].firstMatch
        if reject.waitForExistence(timeout: 15) {
            XCTAssert(reject.isHittable, "The cookie choice can be tapped")
            reject.tap()
            XCTAssertFalse(app.buttons["Shuffle"].waitForExistence(timeout: 2), "The tap stayed on SoundCloud's page")
        }
        sleep(6)
        shot(app, "soundcloud-website")
    }

    @MainActor
    func testSoundCloudLikesListTheirSongs() {
        let app = launch()
        app.tabBars.buttons["Library"].tap()
        app.buttons["SoundCloud"].firstMatch.tap()
        let remove = app.buttons["Remove profile"]
        if remove.waitForExistence(timeout: 3) { remove.tap() }
        let field = app.textFields["Profile link or name"]
        XCTAssert(field.waitForExistence(timeout: 5), "A profile can be entered")
        field.tap()
        field.typeText("forss\n")
        let likes = app.buttons.matching(NSPredicate(format: "label CONTAINS 'SoundCloud likes'")).firstMatch
        XCTAssert(likes.waitForExistence(timeout: 20), "The profile's likes are found")
        shot(app, "soundcloud-library")
        likes.tap()
        openPlayer(app)
        app.buttons["Queue"].tap()
        XCTAssert(app.staticTexts["In this list"].waitForExistence(timeout: 30), "The queue lists the likes")
        shot(app, "soundcloud-likes-queue")
        // The song playing is the selected row in the queue's list (the tab bar has one too).
        let playing = app.collectionViews.buttons.matching(NSPredicate(format: "selected == true")).firstMatch
        XCTAssert(playing.waitForExistence(timeout: 10), "The queue marks the song playing")
        let first = playing.label
        app.buttons["Done"].tap()

        XCTAssert(app.sliders.firstMatch.waitForExistence(timeout: 20), "The song playing can be seeked")
        app.buttons["Next"].firstMatch.tap()
        app.buttons["Queue"].tap()
        let moved = NSPredicate { _, _ in playing.exists && playing.label != first }
        wait(for: [XCTNSPredicateExpectation(predicate: moved, object: nil)], timeout: 20)
        XCTAssertNotEqual(playing.label, first, "Next plays the next song in the likes; selected: \(app.buttons.matching(NSPredicate(format: "selected == true")).allElementsBoundByIndex.map(\.label))")

        // Paused, the app holds the lock screen with a moment of silence; Play goes on in the widget.
        app.buttons["Done"].tap()
        let pause = app.buttons["Pause"].firstMatch
        XCTAssert(pause.waitForExistence(timeout: 20), "The likes play")
        pause.tap()
        let play = app.buttons["Play"].firstMatch
        XCTAssert(play.waitForExistence(timeout: 10), "The likes pause")
        sleep(2)
        play.tap()
        XCTAssert(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 20), "Play continues the likes after the pause")
    }

    @MainActor
    func testSearchFindsSets() {
        let app = launch()
        app.tabBars.buttons["Search"].tap()
        let field = app.searchFields.firstMatch
        let found = field.waitForExistence(timeout: 5)
        shot(app, "search-start")
        XCTAssert(found, "The search field shows")
        field.tap()
        field.typeText("amapiano\n")
        app.buttons["Sets & mixes"].firstMatch.tap()
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch
        XCTAssert(result.waitForExistence(timeout: 25), "hearthis.at or Audius should find sets")
        shot(app, "search")
    }

    @MainActor
    func testDiscoverStaysLoaded() {
        let app = launch()
        app.tabBars.buttons["Discover"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch
        XCTAssert(row.waitForExistence(timeout: 25), "Popular on Audius should load")
        sleep(4)
        XCTAssert(row.exists, "The list stays (it used to load again and again)")
        app.buttons["hearthis.at"].firstMatch.tap()
        XCTAssert(app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch.waitForExistence(timeout: 25), "hearthis.at loads")
        shot(app, "discover")
    }

    @MainActor
    func testPlaylistAndDownload() {
        let app = launch()
        app.tabBars.buttons["Home"].tap()
        let song = app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch
        XCTAssert(song.waitForExistence(timeout: 25), "Popular on Audius should load")
        song.press(forDuration: 1.2)
        app.buttons["Add to playlist"].firstMatch.tap()
        app.buttons["New playlist…"].firstMatch.tap()
        let name = "Test \(Int.random(in: 1000...9999))"
        app.typeText(name)
        app.buttons["Create"].tap()

        song.press(forDuration: 1.2)
        let remove = app.buttons["Remove download"].firstMatch
        if remove.waitForExistence(timeout: 2) {
            // Downloaded by an earlier run: removing it is checked too.
            remove.tap()
            song.press(forDuration: 1.2)
        }
        app.buttons["Download"].firstMatch.tap()

        app.tabBars.buttons["Library"].tap()
        app.staticTexts[name].firstMatch.tap()
        XCTAssert(app.navigationBars[name].waitForExistence(timeout: 5), "The new playlist opens")
        XCTAssert(app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch.exists, "With the song in it")
        let downloaded = app.images["Downloaded"].firstMatch
        XCTAssert(downloaded.waitForExistence(timeout: 90), "The song gets downloaded")
        shot(app, "playlist")
    }

    @MainActor
    func testBosnian() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITests", "-AppleLanguages", "(bs)", "-AppleLocale", "bs_BA"] + Self.freshLook
        app.launch()
        XCTAssert(app.tabBars.buttons["Početna"].waitForExistence(timeout: 10), "The tabs are in Bosnian")
        XCTAssert(app.staticTexts["Popularno ove sedmice na Audiusu"].waitForExistence(timeout: 10))
        shot(app, "bosnian")
    }

    @MainActor
    func testLyricsInNowPlaying() {
        let app = launch()
        app.tabBars.buttons["Home"].tap()
        let song = app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch
        XCTAssert(song.waitForExistence(timeout: 20), "Popular on Audius should load")
        song.tap()
        openPlayer(app)
        let lyrics = app.buttons["Lyrics"]
        if lyrics.isSelected { lyrics.tap() } // left on by an earlier run
        lyrics.tap()
        XCTAssert(lyrics.isSelected, "The lyrics show in place of the cover")
        let looking = app.staticTexts["Looking for lyrics…"]
        let done = NSPredicate(format: "exists == false")
        expectation(for: done, evaluatedWith: looking)
        waitForExpectations(timeout: 20)
        XCTAssertFalse(app.images.matching(NSPredicate(format: "label == 'wifi.exclamationmark'")).firstMatch.exists, "LRCLIB answers")
        shot(app, "lyrics")
        lyrics.tap()
        XCTAssertFalse(lyrics.isSelected, "And the cover comes back")
    }

    @MainActor
    func testAppearanceAndSources() {
        let app = launch()
        app.tabBars.buttons["Library"].tap()
        app.buttons["Settings"].firstMatch.tap()
        XCTAssert(app.navigationBars["Settings"].waitForExistence(timeout: 5), "Settings opens")
        app.buttons["Night indigo"].firstMatch.tap()
        app.buttons["Teal"].firstMatch.tap()
        XCTAssert(app.buttons["Teal"].firstMatch.isSelected, "The accent is picked")
        shot(app, "settings")

        app.swipeUp()
        let radio = app.switches["Radio"].firstMatch
        XCTAssert(radio.waitForExistence(timeout: 5), "Sources can be turned off")
        radio.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(radio.value as? String, "0")
        XCTAssert(app.tabBars.buttons["Radio"].waitForNonExistence(timeout: 5), "Turning radio off removes its tab")
        XCTAssert(app.tabBars.buttons["Library"].exists, "The other tabs stay")
        radio.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(radio.value as? String, "1")
        XCTAssert(app.tabBars.buttons["Radio"].waitForExistence(timeout: 5), "And on brings it back")

        app.buttons["Home screen"].firstMatch.tap()
        XCTAssert(app.switches["Recently played"].waitForExistence(timeout: 5), "Home sections can be turned off")
        shot(app, "home-sections")
        app.navigationBars.buttons.firstMatch.tap()

        app.tabBars.buttons["Home"].tap()
        XCTAssert(app.buttons.matching(NSPredicate(format: "label CONTAINS '·'")).firstMatch.waitForExistence(timeout: 20))
        shot(app, "home-indigo")
    }

    // MARK: - Helpers

    /// Launch arguments win over what earlier runs saved: every test starts with the default look.
    private static let freshLook = ["-tunes.theme", "black", "-tunes.accent", "amber", "-tunes.nowBg", "cover",
                                    "-tunes.hide", "", "-tunes.home", ""]

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UITests", "-AppleLanguages", "(en)"] + Self.freshLook
        app.launch()
        return app
    }

    @MainActor
    private func openPlayer(_ app: XCUIApplication) {
        let mini = app.otherElements["mini-player"].firstMatch
        XCTAssert(mini.waitForExistence(timeout: 5), "The mini player shows what plays")
        mini.tap()
        XCTAssert(app.buttons["Shuffle"].waitForExistence(timeout: 5), "Now Playing opens")
    }

    @MainActor
    private func shot(_ app: XCUIApplication, _ name: String) {
        let png = app.screenshot().pngRepresentation
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["TUNES_SHOTS"] {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }
}
