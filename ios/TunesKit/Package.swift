// swift-tools-version:6.2
// Everything in Tunes for iOS that isn't UI or playback: the track model, the music sources,
// lyrics and the user's data with its rules. Builds on macOS too, so it can be tested
// without a simulator (`swift test`).
import PackageDescription

let package = Package(
    name: "TunesKit",
    platforms: [.iOS("26.1"), .macOS(.v15)],
    products: [.library(name: "TunesKit", targets: ["TunesKit"])],
    targets: [
        .target(name: "TunesKit"),
        .testTarget(name: "TunesKitTests", dependencies: ["TunesKit"]),
    ]
)
