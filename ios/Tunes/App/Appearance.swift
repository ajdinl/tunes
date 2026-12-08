import ImageIO
import SwiftUI
import TunesKit

/// How the app looks, with the web app's choices (`web/src/lib/look.ts`) and the same stored values:
/// theme, accent color (a preset, a custom color or the playing cover's), the Now Playing background,
/// sources the user turned off, and the order of the Home sections. Kept on this phone.
@Observable
final class Appearance {
    enum Theme: String, CaseIterable, Identifiable {
        case black, indigo, light
        var id: Self { self }

        var name: LocalizedStringKey {
            switch self {
            case .black: "Black"
            case .indigo: "Night indigo"
            case .light: "Light"
            }
        }

        var background: RGB {
            switch self {
            case .black: .black
            case .indigo: RGB(28, 31, 58)
            case .light: .white
            }
        }
    }

    enum NowBackground: String, CaseIterable, Identifiable {
        case cover, color, plain
        var id: Self { self }

        var name: LocalizedStringKey {
            switch self {
            case .cover: "Blurred cover"
            case .color: "Cover colors"
            case .plain: "Plain"
            }
        }
    }

    enum HomeSection: String, CaseIterable, Identifiable {
        case recent, smart, stations, popular
        var id: Self { self }

        var name: LocalizedStringKey {
            switch self {
            case .recent: "Recently played"
            case .smart: "Smart playlists"
            case .stations: "My stations"
            case .popular: "Popular this week on Audius"
            }
        }
    }

    struct HomeEntry: Hashable {
        let section: HomeSection
        var on: Bool
    }

    /// Online sources that can be turned off (`HIDEABLE_SOURCES`).
    static let hideableSources: [Source] = [.audius, .hearthis, .mixcloud, .radio]

    var theme: Theme { didSet { store(theme.rawValue, "theme") } }
    /// "amber" and the other presets, "cover", or "#rrggbb".
    var accent: String { didSet { store(accent, "accent") } }
    var nowBackground: NowBackground { didSet { store(nowBackground.rawValue, "nowBg") } }
    var hidden: Set<Source> { didSet { store(Self.hideableSources.filter(hidden.contains).map(\.rawValue).joined(separator: ","), "hide") } }
    /// Every Home section in the user's order, with whether it shows.
    var home: [HomeEntry] {
        didSet { store(home.map { ($0.on ? "" : "-") + $0.section.rawValue }.joined(separator: ","), "home") }
    }
    /// The most vivid color of the playing cover, when the accent or the background uses it.
    private(set) var coverColor: RGB?

    private let defaults: UserDefaults
    @ObservationIgnored private var coverColors: [String: RGB?] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func read(_ key: String) -> String? { defaults.string(forKey: "tunes." + key) }
        theme = read("theme").flatMap(Theme.init) ?? .black
        accent = read("accent").flatMap { Palette.isAccent($0) ? $0 : nil } ?? "amber"
        nowBackground = read("nowBg").flatMap(NowBackground.init) ?? .cover
        hidden = Set((read("hide") ?? "").split(separator: ",").compactMap { Source(rawValue: String($0)) }
            .filter(Self.hideableSources.contains))
        home = Self.parseHome(read("home") ?? "")
    }

    /// "radio,-recent": the order, "-" for a hidden section; sections added later go last.
    static func parseHome(_ value: String) -> [HomeEntry] {
        var out: [HomeEntry] = []
        for part in value.split(separator: ",") {
            let on = !part.hasPrefix("-")
            guard let section = HomeSection(rawValue: String(on ? part : part.dropFirst())),
                  !out.contains(where: { $0.section == section }) else { continue }
            out.append(HomeEntry(section: section, on: on))
        }
        for section in HomeSection.allCases where !out.contains(where: { $0.section == section }) {
            out.append(HomeEntry(section: section, on: true))
        }
        return out
    }

    private func store(_ value: String, _ key: String) {
        defaults.set(value, forKey: "tunes." + key)
    }

    // MARK: Colors

    var isLight: Bool { theme == .light }
    var colorScheme: ColorScheme { isLight ? .light : .dark }
    var background: Color { Color(theme.background) }
    /// Whether screens draw the theme's own background instead of the system one.
    /// (On the Mac always, as the web app does on a computer: the window's own gray is no theme.)
    var paintsBackground: Bool { Platform.isMac || theme == .indigo }
    /// The Mac's sidebar and player bar: a shade off the background.
    var panel: Color { Color(theme.background.mixed(with: isLight ? .black : .white, 0.045)) }

    private var accentRGB: RGB {
        Palette.accent(accent, background: theme.background, light: isLight, cover: coverColor)
    }
    var accentColor: Color { Color(accentRGB) }
    /// Text on an accent-colored background.
    var ink: Color { Color(accentRGB.ink) }
    /// The Now Playing "Cover colors" background: the cover's color, else the accent.
    var glow: Color { Color(coverColor ?? accentRGB) }

    func shows(_ source: Source) -> Bool { !hidden.contains(source) }

    // MARK: Cover color

    private var needsCover: Bool { accent == "cover" || nowBackground == .color }

    /// Follows the playing song's cover; called when the song or the choices change.
    func follow(cover address: String?) async {
        guard needsCover, let address, let url = Media.imageURL(address) else {
            coverColor = nil
            return
        }
        if let known = coverColors[address] {
            coverColor = known
            return
        }
        let found = await Self.vividColor(at: url)
        guard !Task.isCancelled else { return }
        if coverColors.count > 200 { coverColors.removeAll() }
        coverColors[address] = found
        coverColor = found
    }

    private nonisolated static func vividColor(at url: URL) async -> RGB? {
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? Palette.vivid(rgba: pixels) : nil
    }
}

extension Color {
    init(_ rgb: RGB) {
        self.init(red: rgb.r / 255, green: rgb.g / 255, blue: rgb.b / 255)
    }
}

/// The theme's background behind a screen's list (only the indigo theme paints its own).
struct ThemedScreen: ViewModifier {
    @Environment(Appearance.self) private var appearance

    func body(content: Content) -> some View {
        if appearance.paintsBackground {
            content
                .scrollContentBackground(.hidden)
                #if os(iOS)
                .containerBackground(appearance.background, for: .navigation)
                #else
                .background(appearance.background)
                #endif
        } else {
            content
        }
    }
}

extension View {
    func themedScreen() -> some View { modifier(ThemedScreen()) }
}

/// List rows on the theme's background: rows keep the system's own background otherwise,
/// which is black on the indigo theme. Put it on a list's content (rows inherit it).
/// Grouped lists keep their cards, a shade lighter than the background.
struct ThemedRows: ViewModifier {
    let grouped: Bool
    @Environment(Appearance.self) private var appearance

    func body(content: Content) -> some View {
        content.listRowBackground(appearance.paintsBackground ? (grouped ? appearance.panel : .clear) : nil)
    }
}

extension View {
    func themedRows(grouped: Bool = false) -> some View { modifier(ThemedRows(grouped: grouped)) }
}
