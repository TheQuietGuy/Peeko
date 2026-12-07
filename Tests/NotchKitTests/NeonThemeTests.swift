import Foundation
import SwiftUI
import Testing
@testable import NotchKit

@MainActor
@Suite("Neon theme")
struct NeonThemeTests {
    @Test func isSaved() {
        let defaults = UserDefaults(suiteName: "neon-\(UUID().uuidString)")!
        let settings = SettingsStore(defaults: defaults)
        settings.appearance.theme = .neon
        #expect(SettingsStore(defaults: defaults).appearance.theme == .neon)
    }

    @Test func tubeIsCyanWithoutAColourfulSong() {
        #expect(NeonPalette.tube(nil) == NeonPalette.cyan)
        // Grey artwork has no hue worth lighting.
        #expect(NeonPalette.tube(ColorMath.RGB(red: 0.5, green: 0.5, blue: 0.52)) == NeonPalette.cyan)
    }

    @Test func songColourIsPushedVivid() {
        // A dusty rose becomes a bright pink tube: full brightness, saturation raised to 0.75.
        let tube = NeonPalette.tube(ColorMath.RGB(red: 0.6, green: 0.4, blue: 0.45))
        let expected = ColorMath.rgb(hue: ColorMath.hsb(ColorMath.RGB(red: 0.6, green: 0.4, blue: 0.45)).hue, saturation: 0.75, brightness: 1)
        #expect(tube == NotchColor.accent(expected))
    }
}
