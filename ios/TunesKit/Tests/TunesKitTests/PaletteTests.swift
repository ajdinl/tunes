import Testing
@testable import TunesKit

struct PaletteTests {
    @Test func hexRoundTrips() {
        #expect(RGB(hex: "#ffb547")?.hex == "#ffb547")
        #expect(RGB(hex: "ffb547") == nil)
        #expect(RGB(hex: "#ffb54") == nil)
    }

    @Test func accentValuesMatchTheWeb() {
        #expect(Palette.isAccent("amber"))
        #expect(Palette.isAccent("cover"))
        #expect(Palette.isAccent("#12ab9f"))
        #expect(!Palette.isAccent("#12AB9F"))
        #expect(!Palette.isAccent("orange"))
    }

    @Test func darkCustomColorsAreLightenedUntilTheyRead() {
        let navy = RGB(hex: "#101040")!
        let fitted = navy.fitted(to: .black, light: false)
        #expect(fitted.contrast(with: .black) >= 4.5)
        #expect(RGB(hex: "#ffb547")!.fitted(to: .black, light: false) == RGB(hex: "#ffb547")!)
    }

    @Test func presetsHaveAShadePerTheme() {
        let dark = Palette.accent("blue", background: .black, light: false, cover: nil)
        let light = Palette.accent("blue", background: .white, light: true, cover: nil)
        #expect(dark.hex == "#62a8ff")
        #expect(light.hex == "#2563d9")
        #expect(Palette.accent("cover", background: .black, light: false, cover: nil).hex == "#ffb547")
    }

    @Test func inkIsDarkOnBrightColors() {
        #expect(RGB(hex: "#ffb547")!.ink != .white)
        #expect(RGB(hex: "#2563d9")!.ink == .white)
    }

    @Test func vividFindsTheStrongestHue() {
        // Mostly grey with a block of red.
        var pixels: [UInt8] = []
        for i in 0..<100 { pixels += i < 30 ? [220, 30, 40, 255] : [128, 128, 128, 255] }
        let c = Palette.vivid(rgba: pixels)
        #expect(c != nil && c!.r > 200 && c!.g < 60)
        #expect(Palette.vivid(rgba: [UInt8](repeating: 128, count: 400)) == nil)
    }
}
