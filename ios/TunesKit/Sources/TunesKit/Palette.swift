import Foundation

/// The accent color math of the web app (`web/src/lib/color.ts` and `look.ts`): contrast against
/// the theme, readable text on top, and the most vivid color of a cover.
public struct RGB: Sendable, Hashable {
    public var r, g, b: Double  // 0...255

    public init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// "#rrggbb" (lowercase, as the web stores it), or nil.
    public init?(hex: String) {
        guard hex.wholeMatch(of: /#[0-9a-fA-F]{6}/) != nil, let n = Int(hex.dropFirst(), radix: 16) else { return nil }
        self.init(Double((n >> 16) & 255), Double((n >> 8) & 255), Double(n & 255))
    }

    public var hex: String {
        "#" + [r, g, b].map { String(format: "%02x", Int($0.rounded().clamped(to: 0...255))) }.joined()
    }

    public static let white = RGB(255, 255, 255)
    public static let black = RGB(0, 0, 0)

    public func mixed(with other: RGB, _ t: Double) -> RGB {
        RGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    }

    /// WCAG relative luminance.
    public var luminance: Double {
        func channel(_ x: Double) -> Double {
            let v = x / 255
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    public func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Lightened (dark themes) or darkened (light theme) until it stands out from the
    /// background enough for text and thin lines.
    public func fitted(to background: RGB, light: Bool) -> RGB {
        let target = light ? 3.2 : 4.5
        var out = self
        for _ in 0..<20 where out.contrast(with: background) < target {
            out = out.mixed(with: light ? .black : .white, 0.08)
        }
        return out
    }

    /// Text on an accent-colored button: a very dark shade of the color, or white.
    public var ink: RGB {
        let dark = mixed(with: .black, 0.84)
        return dark.contrast(with: self) >= RGB.white.contrast(with: self) ? dark : .white
    }
}

public enum Palette {
    /// Accent presets, each in a shade for the dark themes and one for the light theme.
    public static let presets: [(id: String, dark: RGB, light: RGB)] = [
        ("amber", RGB(hex: "#ffb547")!, RGB(hex: "#c26d00")!),
        ("coral", RGB(hex: "#ff7a66")!, RGB(hex: "#d2412e")!),
        ("pink", RGB(hex: "#ff7eb6")!, RGB(hex: "#c7337a")!),
        ("violet", RGB(hex: "#b592ff")!, RGB(hex: "#7448d6")!),
        ("blue", RGB(hex: "#62a8ff")!, RGB(hex: "#2563d9")!),
        ("teal", RGB(hex: "#40d3c8")!, RGB(hex: "#0a8076")!),
        ("green", RGB(hex: "#7fdc8e")!, RGB(hex: "#2b8a3e")!),
        ("lime", RGB(hex: "#d4e157")!, RGB(hex: "#6f7d00")!),
    ]

    /// Whether a stored accent is valid: a preset, "cover" or "#rrggbb" (`lib/data.ts`).
    public static func isAccent(_ value: String) -> Bool {
        presets.contains { $0.id == value } || value == "cover" || value.wholeMatch(of: /#[0-9a-f]{6}/) != nil
    }

    /// The accent for a theme background. `cover` is the cover's color when the accent follows it;
    /// without one, the default amber.
    public static func accent(_ value: String, background: RGB, light: Bool, cover: RGB?) -> RGB {
        if value == "cover", let cover { return cover.fitted(to: background, light: light) }
        if let custom = RGB(hex: value) { return custom.fitted(to: background, light: light) }
        let preset = presets.first { $0.id == value } ?? presets[0]
        return light ? preset.light : preset.dark
    }

    /// The most vivid color of an image given as RGBA bytes (any size; the app passes 32×32):
    /// pixels grouped by hue, weighted by saturation and mid brightness, and the average of the
    /// strongest group. Nil for a practically grey image.
    public static func vivid(rgba pixels: [UInt8]) -> RGB? {
        var groups = [(w: Double, r: Double, g: Double, b: Double)](repeating: (0, 0, 0, 0), count: 12)
        var total = 0.0
        for i in stride(from: 0, to: pixels.count - 3, by: 4) {
            let r = Double(pixels[i]), g = Double(pixels[i + 1]), b = Double(pixels[i + 2]), a = Double(pixels[i + 3])
            let high = max(r, g, b), low = min(r, g, b)
            let l = (high + low) / 510
            let d = (high - low) / 255
            let s = d == 0 ? 0 : d / (1 - abs(2 * l - 1))
            let w = s * s * max(0, 1 - abs(l - 0.55) * 1.8) * (a / 255)
            total += 1
            guard w >= 0.02 else { continue }
            var h: Double
            if high == r { h = ((g - b) / (high - low) + 6).truncatingRemainder(dividingBy: 6) }
            else if high == g { h = (b - r) / (high - low) + 2 }
            else { h = (r - g) / (high - low) + 4 }
            let k = Int(h * 2) % 12
            groups[k].w += w
            groups[k].r += r * w
            groups[k].g += g * w
            groups[k].b += b * w
        }
        guard let best = groups.max(by: { $0.w < $1.w }), best.w >= total * 0.015 else { return nil }
        return RGB(best.r / best.w, best.g / best.w, best.b / best.w)
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
