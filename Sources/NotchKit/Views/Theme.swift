import SwiftUI

/// Colours from DESIGN.md. The surface is always black, so these are the dark-mode system values.
enum NotchColor {
    static let orange = Color(red: 1, green: 159 / 255, blue: 10 / 255)
    static let green = Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255)
    static let red = Color(red: 1, green: 69 / 255, blue: 58 / 255)
    static let yellow = Color(red: 1, green: 214 / 255, blue: 10 / 255)
    static let blue = Color(red: 10 / 255, green: 132 / 255, blue: 1)
    static let secondaryText = Color.white.opacity(0.55)
    static let buttonFill = Color.white.opacity(0.18)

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
    static let shadow = Color(white: 1, opacity: 0.26)
    /// A key's face: black, a touch lighter under the pointer.
    static let key = Color.black
    static let keyHover = Color(white: 0.11)
    static let edgeWidth: CGFloat = 1.5
    /// How far the plate sits down and right, before Small / Medium / Large.
    static let shadowOffset: CGFloat = 5
}

extension View {
    /// The card look: a faint fill, or on Brutal an opaque face with a hard edge on an offset
    /// plate (opaque, so the plate doesn't show through).
    func notchCard(_ shape: some InsettableShape, brutal: Bool, fill: Color = Color.white.opacity(0.07), scale s: CGFloat) -> some View {
        background(shape.fill(brutal ? Color(white: 0.09) : fill))
            .overlay { if brutal { shape.strokeBorder(BrutalPalette.edge.opacity(0.9), lineWidth: BrutalPalette.edgeWidth) } }
            .background { if brutal { shape.fill(BrutalPalette.shadow).offset(x: 3 * s, y: 3 * s) } }
    }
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
    static var nookTab: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: BlurFade(blur: 3, scale: 1, opacity: 0),
                identity: BlurFade(blur: 0, scale: 1, opacity: 1)
            ).animation(.smooth(duration: 0.22).delay(0.04)),
            removal: .modifier(
                active: BlurFade(blur: 3, scale: 1, opacity: 0),
                identity: BlurFade(blur: 0, scale: 1, opacity: 1)
            ).animation(.easeOut(duration: 0.1))
        )
    }
}


// MARK: Glyph

/// The Glyph theme: white dots on black, and one red.
enum GlyphPalette {
    /// A signal red, kept for what's urgent.
    static let red = Color(red: 0.9, green: 0.15, blue: 0.16)
    /// The unlit dots behind open content: there if you look, gone if you don't.
    static let unlit = Color.white.opacity(0.075)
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
    /// In Glyph, draws this out of LED dots like a dot-matrix display. For bars and big type only:
    /// small text made of dots can't be read.
    func glyphDots(pitch: CGFloat = 2.4) -> some View {
        modifier(GlyphDots(pitch: pitch))
    }

    /// A big number (a timer, a temperature, days left). In Glyph it turns heavy, monospaced and
    /// made of dots, because a thin line of dots disappears.
    func numeral(size: CGFloat, weight: Font.Weight, design: Font.Design = .default) -> some View {
        modifier(Numeral(size: size, weight: weight, design: design))
    }
}

private struct GlyphDots: ViewModifier {
    let pitch: CGFloat
    @Environment(\.glyph) private var glyph

    func body(content: Content) -> some View {
        if glyph {
            content.mask(DotGrid(pitch: pitch, dot: pitch * 0.8))
        } else {
            content
        }
    }
}

private struct Numeral: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    @Environment(\.glyph) private var glyph

    func body(content: Content) -> some View {
        content
            .monospacedDigit()
            .font(glyph ? .system(size: size, weight: .heavy, design: .monospaced) : .system(size: size, weight: weight, design: design))
            .glyphDots(pitch: max(2, (size / 13).rounded(.toNearestOrAwayFromZero)))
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
