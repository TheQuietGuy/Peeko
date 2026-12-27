import AppKit
import CoreText
import SwiftUI

/// Colours from DESIGN.md. The surface is always black, so these are the dark-mode system values.
enum NotchColor {
    static let orange = Color(red: 1, green: 159 / 255, blue: 10 / 255)
    static let green = Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255)
    static let red = Color(red: 1, green: 69 / 255, blue: 58 / 255)
    static let yellow = Color(red: 1, green: 214 / 255, blue: 10 / 255)
    static let blue = Color(red: 10 / 255, green: 132 / 255, blue: 1)
    /// Anything Apple's on-device model writes. Light enough to read on black.
    static let lilac = Color(red: 0.76, green: 0.62, blue: 1)
    /// Clear glass can have a white page behind it, where grey text would vanish.
    static var secondaryText: Color { .white.opacity(onGlass ? 0.8 : 0.55) }
    /// The Glass theme is on. Set by `IslandRootView`.
    /// shortcut: not observed, so greys update when a view next redraws; pass the theme down if that shows.
    nonisolated(unsafe) static var onGlass = false
    static let buttonFill = Color.white.opacity(0.18)

    /// A tinted button's label: paler on clear glass, where blue on a grey blur is hard to read.
    static func label(_ tint: Color) -> Color {
        guard onGlass, let pale = NSColor(tint).usingColorSpace(.sRGB)?.blended(withFraction: 0.45, of: .white) else { return tint }
        return Color(nsColor: pale)
    }

    static func accent(_ rgb: ColorMath.RGB) -> Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// The Brutal theme's colours: flat, saturated, no gradients.
/// Brutal, graphic rather than loud: black and white like a printed poster. A crisp white
/// outline, a solid offset plate instead of a soft shadow, keys that press down. Colour comes
/// only from what's happening: the action's own tint on its key, the song's colour on the plate.
enum BrutalPalette {
    /// Outline and lit keys: near-white, so it's sharp without glaring.
    static let edge = Color(white: 0.96)
    /// The offset plate: a pale grey that reads on any wallpaper without shouting.
    static let shadow = Color(white: 1, opacity: 0.34)
    /// A key's face: black, a touch lighter under the pointer.
    static let key = Color.black
    static let keyHover = Color(white: 0.11)
    static let edgeWidth: CGFloat = 2
    /// How far the plate sits down and right, before Small / Medium / Large.
    static let shadowOffset: CGFloat = 6
}

/// The one set of sizes every panel shares, before the notch's scale. Inner shapes use
/// `innerRadius` (the card's radius less its padding) so corners nest evenly.
enum NotchStyle {
    static let cardRadius: CGFloat = 14
    static let innerRadius: CGFloat = 9
    static let cardPadding: CGFloat = 10
    static let gap: CGFloat = 8
    /// On clear glass a card is a darker pane: a light one over a bright window washes its text out.
    static var cardFill: Color { NotchColor.onGlass ? .black.opacity(0.24) : .white.opacity(0.07) }
    static var cardHover: Color { NotchColor.onGlass ? .black.opacity(0.1) : .white.opacity(0.11) }

    static func card(_ s: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: cardRadius * s, style: .continuous)
    }
}

/// A panel card in the shared shape and fill, lighter under the pointer when it opens something.
private struct PanelCard: ViewModifier {
    var hovering = false
    @Environment(\.brutal) private var brutal
    @Environment(\.notchScale) private var s

    func body(content: Content) -> some View {
        content.notchCard(NotchStyle.card(s), brutal: brutal, fill: hovering ? NotchStyle.cardHover : NotchStyle.cardFill, scale: s)
    }
}

extension View {
    func panelCard(hovering: Bool = false) -> some View {
        modifier(PanelCard(hovering: hovering))
    }

    /// The card look: a faint fill, or on Brutal an opaque face with a hard edge on an offset
    /// plate (opaque, so the plate doesn't show through).
    func notchCard(_ shape: some InsettableShape, brutal: Bool, fill: Color = NotchStyle.cardFill, scale s: CGFloat) -> some View {
        background(shape.fill(brutal ? Color(white: 0.09) : fill))
            .overlay { if brutal { shape.strokeBorder(BrutalPalette.edge.opacity(0.9), lineWidth: BrutalPalette.edgeWidth) } }
            .background { if brutal { shape.fill(BrutalPalette.shadow).offset(x: 3 * s, y: 3 * s) } }
    }
}

/// Neon: at most two accents on pure black. The tube takes the song's colour, pushed vivid so it
/// reads as light; cyan when nothing's playing or the artwork has no colour to give.
enum NeonPalette {
    static let cyan = Color(red: 0, green: 240 / 255, blue: 1)
    static let pink = Color(red: 1, green: 42 / 255, blue: 157 / 255)
    static let violet = Color(red: 157 / 255, green: 77 / 255, blue: 1)

    /// The tube's colours, turning slowly around it: the song's (or cyan) leads, then pink,
    /// violet and cyan, back round to the lead so the gradient has no seam.
    static func tubeColors(_ lead: Color) -> [Color] {
        [lead, pink, violet, cyan, lead]
    }

    /// The song's colour as a tube: full brightness and at least 0.75 saturation. Greys and
    /// near-whites (saturation under 0.2) have no hue worth keeping, so they fall back to cyan.
    static func tube(_ rgb: ColorMath.RGB?) -> Color {
        guard let rgb else { return cyan }
        let hsb = ColorMath.hsb(rgb)
        guard hsb.saturation >= 0.2 else { return cyan }
        return NotchColor.accent(ColorMath.rgb(hue: hsb.hue, saturation: max(hsb.saturation, 0.75), brightness: 1))
    }
}

extension View {
    /// Neon's glow: three soft copies of the view in its own colour, tight to wide. Three reads as
    /// neon; more starts to look like Las Vegas. Nil draws nothing extra.
    @ViewBuilder
    func neonGlow(_ color: Color?, scale s: CGFloat = 1) -> some View {
        if let color {
            shadow(color: color, radius: 2 * s)
                .shadow(color: color.opacity(0.7), radius: 6 * s)
                .shadow(color: color.opacity(0.35), radius: 14 * s)
        } else {
            self
        }
    }
}

extension NotchTheme {
    /// Each theme's own typeface, bundled with the app (all SIL Open Font License): Bricolage
    /// Grotesque for Black (open and plain when small, ink traps when big), Outfit for Glass, Space Grotesk for Brutal, Doto (a real dot-matrix face) for Dot
    /// Matrix and Tilt Neon, bent like glass tube, for Neon.
    var fontFamily: String {
        switch self {
        case .black: "Bricolage Grotesque"
        case .glass: "Outfit"
        case .brutal: "Space Grotesk"
        case .glyph: "Doto"
        case .neon: "Tilt Neon"
        }
    }

    /// Text in this theme's typeface. Falls back to the system font if the font didn't load.
    func font(size: CGFloat, weight: Font.Weight) -> Font {
        guard ThemeFonts.loaded else { return .system(size: size, weight: weight) }
        return Font(ctFont(size: size, weight: weight))
    }

    /// The same typeface for AppKit text, like the scrolling song title.
    func nsFont(size: CGFloat, weight: Font.Weight) -> NSFont {
        guard ThemeFonts.loaded else { return .systemFont(ofSize: size, weight: weight.ns) }
        return ctFont(size: size, weight: weight) as NSFont
    }

    /// The bundled fonts are variable, so the weight is set on their weight axis directly; asking
    /// for a family plus a weight trait silently falls back to the system font.
    private func ctFont(size: CGFloat, weight: Font.Weight) -> CTFont {
        var weight = weight
        var size = size
        switch self {
        // Thin dots vanish at notch sizes, so Doto is never lighter than bold, and small text
        // gets the biggest dots, like the bigger lamps on an LED sign's small lettering.
        case .glyph: weight = size < 15 ? .black : weight.atLeastBold; size *= size < 15 ? 1.15 : 1.08
        // Tilt Neon has one weight; it's drawn a little bigger to match the others' height.
        case .neon: size *= 1.06
        default: break
        }
        var axes: [Int: CGFloat] = [0x7767_6874: weight.axisValue] // 'wght'
        if self == .glyph { axes[0x524F_4E44] = 100 } // 'ROND': round dots, like an LED sign
        if self == .black { axes[0x6F70_737A] = min(max(size, 12), 96) } // 'opsz' follows the size
        let descriptor = CTFontDescriptorCreateWithAttributes([
            kCTFontFamilyNameAttribute: fontFamily,
            kCTFontVariationAttribute: axes,
            // Tabular digits built in: SwiftUI's  rebuilds the font and loses
            // the weight axis, so a semibold timer would turn thin.
            kCTFontFeatureSettingsAttribute: [[
                kCTFontOpenTypeFeatureTag: "tnum", kCTFontOpenTypeFeatureValue: 1,
            ]],
        ] as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }
}

private struct NeonKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = NotchTheme.black
}

private struct BrutalKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the Brutal theme is on, so shared controls can switch to hard edges.
    var brutal: Bool {
        get { self[BrutalKey.self] }
        set { self[BrutalKey.self] = newValue }
    }

    /// The theme the notch is drawn in, for views that style themselves per theme.
    var notchTheme: NotchTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }

    /// The neon tube's colour while the Neon theme is on, nil otherwise.
    var neon: Color? {
        get { self[NeonKey.self] }
        set { self[NeonKey.self] = newValue }
    }
}

extension TimerMode {
    /// Every kind of timer shares the timer orange, as on iPhone.
    var tint: Color { NotchColor.orange }

    var title: LocalizedStringKey {
        switch self {
        case .plain: "Timer"
        case .focus: "Focus"
        case .rest: "Break"
        }
    }

    var symbol: String {
        switch self {
        case .plain: "timer"
        case .focus: "brain.head.profile.fill"
        case .rest: "cup.and.saucer.fill"
        }
    }
}

enum Motion {
    /// Spring for a change of presentation. Opening has the give of the iPhone's island: a quick
    /// spring that overshoots a little and settles back. Closing (to anything smaller than
    /// where it was) settles critically damped, so it never bounces. `style` makes every opening
    /// livelier or calmer.
    static func shape(
        from previous: IslandPresentation? = nil,
        to presentation: IslandPresentation,
        reduceMotion: Bool,
        theme: NotchTheme = .black,
        style: MotionStyle = .standard
    ) -> Animation {
        if reduceMotion {
            return .easeInOut(duration: 0.2)
        }
        switch presentation {
        case .hidden(peek: true):
            return spring(0.34, 0.76, style)
        case .hidden:
            // Retracting: smooth and deliberate, no overshoot, so it settles exactly at the edge.
            return .smooth(duration: style == .calm ? 0.5 : 0.42)
        default:
            break
        }
        if let previous, isClosing(from: previous, to: presentation) {
            return .spring(response: style == .calm ? 0.42 : 0.38, dampingFraction: 1)
        }
        if theme == .glyph {
            // Precise, like a display changing: quick, with only a hint of settle.
            return .spring(response: style == .calm ? 0.38 : 0.32, dampingFraction: style == .springy ? 0.8 : 0.92)
        }
        if theme == .brutal {
            // Snaps open like a physical switch: quick and critically damped. Springy keeps a
            // little give, because the user asked for it.
            return .spring(response: style == .calm ? 0.36 : 0.3, dampingFraction: style == .springy ? 0.82 : 1)
        }
        // About 0.2 bounce: lively but never wobbly, the range Apple calls brisk to playful and
        // what the best notch apps settle on. Springy adds more; Calm takes it away.
        switch presentation {
        case .idle, .compact, .hidden:
            return spring(0.4, 0.76, style)
        case .alert:
            return spring(0.38, 0.74, style)
        case .expanded, .drop:
            return spring(0.38, 0.76, style)
        case .nook:
            // Home and its panels are big: the same bounce in points would look like a wobble.
            return spring(0.4, 0.82, style)
        }
    }

    /// Views that open below the camera (music, Home and the panels, a drop, an approval),
    /// rather than sitting beside it.
    static func isOpenView(_ presentation: IslandPresentation) -> Bool {
        rank(presentation) >= 4
    }

    /// True when the shape is shrinking to a smaller kind of view, like the open notch going
    /// back to the activity beside the camera.
    static func isClosing(from previous: IslandPresentation, to presentation: IslandPresentation) -> Bool {
        rank(presentation) < rank(previous)
    }

    private static func rank(_ presentation: IslandPresentation) -> Int {
        switch presentation {
        case .hidden: 0
        case .idle: 1
        case .compact: 2
        case .alert(let alert): alert.usesExpandedLayout ? 4 : 3
        case .expanded, .nook, .drop: 4
        }
    }

    /// A spring tuned by `style`: Springy is a little quicker with more bounce, Calm a little
    /// slower and doesn't bounce at all.
    static func spring(_ response: Double, _ dampingFraction: Double, _ style: MotionStyle) -> Animation {
        switch style {
        case .standard: .spring(response: response, dampingFraction: dampingFraction)
        case .springy: .spring(response: response * 0.95, dampingFraction: damping(dampingFraction, style))
        case .calm: .spring(response: response * 1.12, dampingFraction: damping(dampingFraction, style))
        }
    }

    /// Springy takes away 0.1 of the damping, but never below 0.56 (about 12 % overshoot):
    /// lower than that reads as a wobble rather than a bounce.
    static func damping(_ value: Double, _ style: MotionStyle) -> Double {
        switch style {
        case .standard: value
        case .springy: max(value - 0.1, 0.56)
        case .calm: 1
        }
    }

    static let settings = Animation.spring(response: 0.3, dampingFraction: 1)
    /// The open notch growing or shrinking to fit what's in it.
    static func resize(_ style: MotionStyle = .standard) -> Animation {
        spring(0.38, 0.86, style)
    }

    /// The resting shape lifting under the pointer: quick, with a small pulse that says "click me".
    static func hover(_ style: MotionStyle = .standard) -> Animation {
        spring(0.3, 0.75, style)
    }
}

/// Sizes inside the compact shape scale with its thickness and with Small / Medium / Large.
struct CompactScale {
    let height: CGFloat
    var size: CGFloat = 1

    var icon: CGFloat { (height * 0.62 * size).rounded() }
    var padding: CGFloat { ((height - icon) / 2).rounded(.down) }
    var fontSize: CGFloat { min(max(height * 0.4 * size, 10), 18) }
}

private struct NotchScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// Small / Medium / Large multiplier for everything drawn inside the notch.
    var notchScale: CGFloat {
        get { self[NotchScaleKey.self] }
        set { self[NotchScaleKey.self] = newValue }
    }
}

private struct BlurFade: ViewModifier {
    var blur: CGFloat
    var scale: CGFloat
    var opacity: Double

    func body(content: Content) -> some View {
        content
            .blur(radius: blur)
            .scaleEffect(scale, anchor: .top)
            .opacity(opacity)
    }
}

extension AnyTransition {
    /// An open view (music, Home, a panel) appearing: it fades in with a light blur while the
    /// shape grows, and `StretchWithShell` grows it with the shape. Leaving, it shrinks with the
    /// shape back into the notch and fades as it goes. The blur stays light: heavy blur over a large view looks
    /// smeared and costs frames.
    static var islandOpenContent: AnyTransition {
        .asymmetric(
            // In just behind the shape (it leads, the content follows); out before it shrinks.
            insertion: .modifier(
                active: BlurFade(blur: 6, scale: 1, opacity: 0),
                identity: BlurFade(blur: 0, scale: 1, opacity: 1)
            ).animation(.easeOut(duration: 0.2).delay(0.06)),
            removal: .modifier(
                active: BlurFade(blur: 2, scale: 1, opacity: 0),
                identity: BlurFade(blur: 0, scale: 1, opacity: 1)
            ).animation(.easeIn(duration: 0.12))
        )
    }

    /// Glyph's open view lights up left to right, like an LED display scanning in.
    static var glyphOpenContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: ScanIn(progress: 0), identity: ScanIn(progress: 1))
                .animation(.easeOut(duration: 0.3).delay(0.05)),
            removal: .opacity.animation(.easeIn(duration: 0.1))
        )
    }

    /// What sits beside the camera: it fades as soon as the shape starts opening, and comes back
    /// once a closing shape is nearly compact again.
    /// The second activity's symbol: in once its bubble has slid clear of the shape, and out
    /// before the bubble slides back in.
    static var bubbleContent: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.7)).animation(.easeOut(duration: 0.2).delay(0.12)),
            removal: .opacity.combined(with: .scale(scale: 0.7)).animation(.easeIn(duration: 0.1))
        )
    }

    static var islandCompactContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: BlurFade(blur: 2, scale: 0.94, opacity: 0),
                identity: BlurFade(blur: 0, scale: 1, opacity: 1)
            ).animation(.easeOut(duration: 0.16).delay(0.08)),
            removal: .modifier(
                active: BlurFade(blur: 2, scale: 1, opacity: 0),
                identity: BlurFade(blur: 0, scale: 1, opacity: 1)
            ).animation(.easeOut(duration: 0.08))
        )
    }

    /// Switching tabs while Home is open: a quick, soft crossfade, like a segmented control.
    /// One page to another. `step` is the way along the strip (1 right, -1 left): the new page
    /// slides in from that side and the old one leaves the other way, so the pages feel like a
    /// row of places. 0 (or Reduce Motion) just crossfades.
    @MainActor static func nookTab(step: Int) -> AnyTransition {
        let shift = CGFloat(step) * 28
        return .asymmetric(
            insertion: .modifier(
                active: BlurFade(blur: 3, scale: 1, opacity: 0),
                identity: BlurFade(blur: 0, scale: 1, opacity: 1)
            ).combined(with: .offset(x: shift)).animation(.spring(response: 0.34, dampingFraction: 0.86).gentle.delay(0.03)),
            removal: .modifier(
                active: BlurFade(blur: 3, scale: 1, opacity: 0),
                identity: BlurFade(blur: 0, scale: 1, opacity: 1)
            ).combined(with: .offset(x: -shift)).animation(.easeOut(duration: 0.12))
        )
    }
}


// MARK: Glyph

/// The Glyph theme: white dots on black, and one red.
enum GlyphPalette {
    /// A signal red, kept for what's urgent.
    static let red = Color(red: 0.9, green: 0.15, blue: 0.16)
    /// The unlit dots behind open content: there if you look, gone if you don't.
    static let unlit = Color.white.opacity(0.13)
    static let gridPitch: CGFloat = 6
    static let gridDot: CGFloat = 1.5
}

private struct GlyphKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the Glyph theme is on.
    var glyph: Bool {
        get { self[GlyphKey.self] }
        set { self[GlyphKey.self] = newValue }
    }
}

/// A grid of round dots. Drawn once per size, so keep its frame fixed while things move.
struct DotGrid: View {
    var pitch: CGFloat
    var dot: CGFloat
    var color: Color = .white

    var body: some View {
        Canvas { context, size in
            var path = Path()
            var y = pitch / 2
            while y < size.height {
                var x = pitch / 2
                while x < size.width {
                    path.addEllipse(in: CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot))
                    x += pitch
                }
                y += pitch
            }
            context.fill(path, with: .color(color))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {

    /// A big number (a timer, a temperature, days left). In Glyph it turns heavy, monospaced and
    /// made of dots, because a thin line of dots disappears.
    func numeral(size: CGFloat, weight: Font.Weight) -> some View {
        modifier(Numeral(size: size, weight: weight))
    }
}

/// Text in the theme's own display style, the way Dot Matrix lights its numbers in dots: Glass
/// frosts toward the bottom, Brutal sits on a hard offset plate, Neon glows (in the text's own
/// colour, or the tube's with `tubeGlow`). Black stays clean. Used by big numbers and lyrics.
struct ThemeStyle: ViewModifier {
    let size: CGFloat
    var tubeGlow = false
    /// Off for text that shouldn't draw the eye, like lyric lines not being sung.
    var glows = true
    @Environment(\.notchTheme) private var theme
    @Environment(\.neon) private var neon

    func body(content: Content) -> some View {
        switch theme {
        case .glass:
            content.mask(LinearGradient(colors: [.white, .white.opacity(0.62)], startPoint: .top, endPoint: .bottom))
        case .brutal:
            content.shadow(color: BrutalPalette.shadow, radius: 0, x: max(1, size * 0.05), y: max(1, size * 0.05))
        case .neon:
            if !glows {
                content
            } else if tubeGlow {
                content.neonGlow(neon, scale: size / 40)
            } else {
                // Blurred copies glow in the text's own colour, so an orange timer glows orange.
                content.background {
                    content.blur(radius: size * 0.08)
                    content.blur(radius: size * 0.22).opacity(0.7)
                }
            }
        case .black, .glyph:
            content
        }
    }
}

extension View {
    func themeStyled(size: CGFloat, tubeGlow: Bool = false, glows: Bool = true) -> some View {
        modifier(ThemeStyle(size: size, tubeGlow: tubeGlow, glows: glows))
    }
}

/// Big numbers (clocks, temperatures, stats, days left) in the theme's display face and style:
/// heavy Mono in dots, Rounded and frosted, Expanded on a plate, Condensed and glowing. Black
/// keeps clean SF. The colour still comes from the caller.
private struct Numeral: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.notchTheme) private var theme

    func body(content: Content) -> some View {
        content.font(font).themeStyled(size: size)
    }

    private var font: Font {
        switch theme {
        case .glyph: theme.font(size: size, weight: .black)
        case .brutal: theme.font(size: size, weight: .bold) // poster numbers, never thin
        default: theme.font(size: size, weight: weight)
        }
    }
}

/// Reveals content from the leading edge, with a short soft front like a scan line.
private struct ScanIn: ViewModifier, Animatable {
    var progress: Double
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.mask {
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: max(0, progress * 1.15 - 0.15)),
                    .init(color: .clear, location: min(1, progress * 1.15)),
                ],
                startPoint: .leading, endPoint: .trailing
            )
        }
    }
}

/// Neon's tube along the open notch's edge, with a white-hot core. It flickers on once as the
/// notch opens, like a sign warming up: two dim flashes then full, in under half a second (WCAG
/// allows three flashes a second). Never loops. With Reduce Motion it simply lights.
struct NeonTube<S: Shape>: View {
    let shape: S
    let color: Color
    /// 0 at rest, 1 once open.
    let lit: Double
    let scale: CGFloat
    /// The shape hangs from the screen's top edge: no tube along it.
    let hangs: Bool
    /// Something just finished (a timer, a focus session, a build): the tube runs once through
    /// every colour, a smooth sweep with no flashing, then settles back.
    var celebrating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ignitions = 0
    @State private var celebrations = 0

    var body: some View {
        let width = 1.5 * scale
        let room = -24 * scale
        // The colours turn once every 8 seconds while it's open, and hold still with Reduce Motion
        // or while closed, so nothing redraws for a notch nobody's looking at.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || lit < 0.01)) { context in
            let turn = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8) / 8
            let gradient = AngularGradient(colors: NeonPalette.tubeColors(color), center: .center, angle: .degrees(turn * 360))
            ZStack {
                // Glow as blurred copies, not shadows: a shadow takes one colour, and this light
                // should carry every colour of the tube.
                shape.stroke(gradient, lineWidth: width * 4).blur(radius: 10 * scale).opacity(0.55)
                shape.stroke(gradient, lineWidth: width * 2).blur(radius: 3 * scale)
                shape.stroke(gradient, lineWidth: width)
                shape.stroke(Color.white.opacity(0.7), lineWidth: width * 0.4)
            }
        }
        .mask {
            Rectangle()
                .padding(.horizontal, room)
                .padding(.bottom, room)
                .padding(.top, hangs ? width : room)
        }
        .keyframeAnimator(initialValue: 1.0, trigger: ignitions) { tube, power in
            tube.opacity(lit * power)
        } keyframes: { _ in
            KeyframeTrack {
                if reduceMotion {
                    LinearKeyframe(1, duration: 0.01)
                } else {
                    LinearKeyframe(0, duration: 0.01)
                    LinearKeyframe(0.7, duration: 0.05)
                    LinearKeyframe(0.7, duration: 0.08)
                    LinearKeyframe(0.15, duration: 0.05)
                    LinearKeyframe(0.15, duration: 0.1)
                    LinearKeyframe(1, duration: 0.14)
                }
            }
        }
        .keyframeAnimator(initialValue: 0.0, trigger: celebrations) { tube, hue in
            tube.hueRotation(.degrees(hue))
        } keyframes: { _ in
            KeyframeTrack {
                if reduceMotion {
                    LinearKeyframe(0, duration: 0.01)
                } else {
                    CubicKeyframe(360, duration: 1.4)
                    LinearKeyframe(0, duration: 0.001)
                }
            }
        }
        .onChange(of: lit > 0.5) { _, open in if open { ignitions += 1 } }
        .onChange(of: celebrating, initial: true) { _, now in if now { celebrations += 1 } }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A one-off burst of neon confetti from the middle of the shape: thirty pieces fly out, fall a
/// little and fade within 1.4 seconds. No flashing; only shown without Reduce Motion.
struct ConfettiBurst: View {
    let scale: CGFloat
    @State private var start = Date()
    /// Over: the clock stops, so a long alert doesn't keep redrawing an empty canvas.
    @State private var done = false

    private static let colors = [NeonPalette.cyan, NeonPalette.pink, NeonPalette.violet, NotchColor.yellow, NotchColor.green]
    static let duration = 1.4

    /// Where piece `i` is after `t` seconds, from the centre: deterministic, so it's testable.
    static func position(_ i: Int, at t: Double) -> CGPoint {
        let angle = Double(i) * 2.399963  // the golden angle spreads them evenly
        let speed = 70 + Double((i * 37) % 60)
        return CGPoint(x: cos(angle) * speed * t, y: sin(angle) * speed * t * 0.6 + 60 * t * t)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: done)) { context in
            let t = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                guard t < Self.duration else { return }
                let centre = CGPoint(x: size.width / 2, y: size.height * 0.45)
                for i in 0..<30 {
                    let p = Self.position(i, at: t)
                    let rect = CGRect(x: centre.x + p.x * scale, y: centre.y + p.y * scale, width: 4 * scale, height: 2.4 * scale)
                    canvas.opacity = max(0, 1 - t / Self.duration)
                    canvas.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(Self.colors[i % Self.colors.count]))
                }
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(Self.duration))
            done = true
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}


/// Registers the bundled theme fonts once, on first use. In the app they're in
/// Contents/Resources/Fonts; in tests and `swift run` they're read from the source tree.
enum ThemeFonts {
    static let loaded: Bool = {
        let inApp = Bundle.main.resourceURL?.appendingPathComponent("Fonts")
        let inSource = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../../../Support/Fonts").standardized
        guard let dir = [inApp, inSource].compactMap({ $0 })
            .first(where: { FileManager.default.fileExists(atPath: $0.appendingPathComponent("Doto.ttf").path) }),
            let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return false }
        let fonts = files.filter { $0.pathExtension == "ttf" }
        CTFontManagerRegisterFontURLs(fonts as CFArray, .process, true, nil)
        return true
    }()
}

private extension Font.Weight {
    static let scale: [(Font.Weight, CGFloat, NSFont.Weight)] = [
        (.ultraLight, 200, .ultraLight), (.thin, 100, .thin), (.light, 300, .light),
        (.regular, 400, .regular), (.medium, 500, .medium), (.semibold, 600, .semibold),
        (.bold, 700, .bold), (.heavy, 800, .heavy), (.black, 900, .black),
    ]
    var axisValue: CGFloat { Self.scale.first { $0.0 == self }?.1 ?? 400 }
    var ns: NSFont.Weight { Self.scale.first { $0.0 == self }?.2 ?? .regular }
    var atLeastBold: Font.Weight { axisValue < 700 ? .bold : self }
}

extension View {
    /// Text in the current theme's typeface. Use this in the notch instead of `.system(size:)`.
    func notchFont(_ size: CGFloat, weight: Font.Weight = .regular) -> some View {
        modifier(NotchFont(size: size, weight: weight))
    }
}

private struct NotchFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.notchTheme) private var theme
    func body(content: Content) -> some View { content.font(theme.font(size: size, weight: weight)) }
}
