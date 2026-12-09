# Tunes for iPhone and Mac (native)

A native SwiftUI version of Tunes for iOS 26.1+ and macOS 26+ (one app, one code base). Like the [phone-only web version](https://ajdinl.github.io/tunes/), it needs no computer or server: it talks to the free sources directly and keeps everything on the phone.

**In this version:** Audius, hearthis.at, Mixcloud, SoundCloud links and internet radio (radio-browser.info, featured stations, live song titles); one search across all of them with categories (songs, sets & mixes, artists, stations), where a pasted Mixcloud or SoundCloud link opens the show, track, set, playlist or profile, and "Search SoundCloud" opens SoundCloud's website inside the app (search, sign in, your feed and likes) with a Play in Tunes bar on track, set and profile pages whose menu also saves to favorites and playlists; Library → SoundCloud plays your public likes (from your profile link) song after song; the queue lists the songs of a playing SoundCloud set, profile or likes, a tap jumps to one, and next/previous, the position slider and the cover follow the song inside it; on the Mac, a SoundCloud or Mixcloud link dropped on the window, pasted, or played with Playback → Play Copied Link (⇧⌘V) plays; Discover with genres and periods; Audius artist pages; favorites, saved stations, history (once per day with how many times), playlists (rename, reorder, delete), smart playlists; downloads of songs, sets and whole playlists for listening without a connection (not Mixcloud, and on hearthis.at only where the DJ allows it); lyrics from LRCLIB in Now Playing (synced lines follow the music, tap one to jump there); Settings with the web app's look: theme (black, night indigo, light), accent color (eight presets, a custom color, or the playing cover's color), Now Playing background (blurred cover, cover colors, plain), music sources you can turn off, and which Home sections show in what order; English and Bosnian (follows the phone's language, or Settings → Tunes → Language); a queue you can reorder; shuffle and repeat; sleep timer; AirPlay. Music keeps playing with the screen locked, and the lock screen, Control Center and CarPlay show the song with previous/next.

Offline buffer: the song that plays and the next ones (two by default) are fetched to the device, and a stalled stream goes on from that copy at the same second. It cleans itself: songs not played for 3 days go, and over its size (2 GB by default) the ones used longest ago go first; it lives in Caches, which the system may also empty. Settings → Offline playback.

Mixcloud and SoundCloud play through their official widgets in hidden web views (`WidgetPlayer`, one page per service in `Widgets.swift`), the same way the web app does; they are never downloaded or buffered. On the lock screen they show the title, artist and cover (set in the widget's Media Session, since iOS shows whatever plays the audio); inside a SoundCloud set, profile or likes, the song playing now and its cover. The widgets' own ±seconds buttons are refused there (iOS would show them instead of previous/next), and the lock screen's previous, next and position slider go to the app. While a widget waits paused, the app plays a moment of silence itself (`holdNowPlaying`) so iOS keeps Tunes as the app the lock screen and the headphones' play button belong to; if iOS ends the web view's process meanwhile, the page loads again and Play continues the same song of a set or likes (`song` in `load`, also saved with the queue). SoundCloud's search API needs a paid key, so searching there happens on SoundCloud's own website (a `WebPage`); the site and Tunes pause each other.

**On the Mac** it is laid out like the web app on a computer (black, a sidebar with the places, the library and the playlists; a player bar along the bottom with the controls, position, lyrics, queue, AirPlay and volume), the menu bar has a small player, the Playback menu has ⌘P, ⌘→ and ⌘←, and the media keys work. Settings are also under ⌘,.

**Not yet:** languages other than English and Bosnian, share links, moving data from the web app.

## Layout

- `TunesKit/`: a Swift package with everything that isn't UI or playback: the track model (the web app's JSON shape, so data and share links mean the same in both), the sources, LRCLIB lyrics, and the user's data with the web app's rules (`lib/data.ts`). It builds on macOS too: `cd ios/TunesKit && swift test`.
- `Tunes/`: the app. `Playback/` is the player (AVPlayer, audio session, lock screen and CarPlay), `Views/` the screens, `Components/` the shared pieces. The Xcode project picks up new files in this folder by itself.

## Run on the Mac

```
cd ios
xcodebuild -project Tunes.xcodeproj -scheme Tunes -configuration Release -destination "platform=macOS" -derivedDataPath build/mac
cp -R build/mac/Build/Products/Release/Tunes.app /Applications/
```

The Mac build is signed to run locally, so it needs no Apple ID and doesn't expire.

## Install on your iPhone with a cable (free Apple ID)

1. Install Xcode from the App Store, open it once and agree to the license.
2. Xcode → Settings → Accounts → **+** → Apple ID, and sign in.
3. Open `ios/Tunes.xcodeproj`. Select the **Tunes** target → **Signing & Capabilities** → Team: your name (Personal Team). If Xcode says the bundle identifier is taken, change it to something of your own, such as `com.yourname.tunes`.
4. Connect the iPhone with the cable and unlock it. Pick it at the top of the Xcode window, next to **Tunes**.
5. On the iPhone, turn on **Settings → Privacy & Security → Developer Mode** (it restarts), if Xcode asks for it.
6. Press **Run** (▶ or ⌘R) in Xcode.
7. The first time, the iPhone refuses to open an app from an unknown developer: **Settings → General → VPN & Device Management** → your Apple ID → **Trust**. Then open Tunes.

With a free Apple ID the app works for **7 days**. Then it stops opening until you sign it again (connect the phone and press Run). Your favorites, history and settings stay.

### No more cable every week: SideStore

[SideStore](https://sidestore.io) re-signs the app on the phone itself over Wi-Fi, before the 7 days run out, so you don't need the Mac or the cable after the first setup. Set it up once with its guide, then build an `.ipa` (Xcode → Product → Archive → Distribute App → Custom → Release Testing, or Debugging) and install it through SideStore. A free Apple ID allows 3 such apps on a phone.
