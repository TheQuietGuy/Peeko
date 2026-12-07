import CoreGraphics

/// Overall size of everything the notch shows. Large is the original design.
public enum NotchSize: String, CaseIterable, Sendable, Codable, Identifiable {
    case small
    case medium
    case large

    public var id: String { rawValue }

    /// Multiplier applied to ears, alerts, expanded views and all content inside them.
    public var scale: CGFloat {
        switch self {
        case .small: 0.8
        case .medium: 0.9
        case .large: 1
        }
    }
}

/// How Home and its tabs are laid out when the notch opens.
public enum NookLayout: String, CaseIterable, Sendable, Codable, Identifiable {
    /// A compact panel: music on the left, rows beside it.
    case standard
    /// A long, short panel across the top of the screen with a row of widgets you scroll through.
    case elongated

    public var id: String { rawValue }
}

/// How the notch is drawn.
public enum NotchTheme: String, CaseIterable, Sendable, Codable, Identifiable {
    /// Solid black, so the extension reads as part of the notch.
    case black
    /// Frosted glass that shows a blur of what's behind it, with softer, springier motion. The
    /// part around the camera stays black so the notch itself doesn't show through.
    case glass
    /// Neo-brutalist, graphic rather than loud: once it opens the black body gains a crisp white
    /// outline and a solid offset plate instead of a soft shadow, and moves without bounce. The
    /// resting notch stays plain black.
    case brutal
    /// "Dot Matrix" in Settings. Monochrome, after LED dot-matrix displays: pure black, a faint
    /// grid of unlit dots once it opens, big numbers and the music bars drawn in lit dots, and
    /// red kept for what's urgent. Crisp motion with only a hint of settle.
    case glyph
    /// Cyberpunk neon: pure black, and once it opens a glowing tube traces the edge in the song's
    /// colour (cyan when nothing's playing) that flickers on once, like a sign warming up. The
    /// current lyric and Pip's eyes glow too. The resting notch stays plain black.
    case neon

    public var id: String { rawValue }
}

/// How lively the notch moves as it opens, closes and changes. Standard is the original.
public enum MotionStyle: String, CaseIterable, Sendable, Codable, Identifiable {
    /// More bounce, a touch quicker.
    case springy
    case standard
    /// No bounce, a touch slower.
    case calm

    public var id: String { rawValue }
}

/// What displays without a notch show: a notch of their own, or a floating pill like the Dynamic
/// Island. MacBooks with a notch always use the real one.
public enum ExternalDisplayStyle: String, CaseIterable, Sendable, Codable, Identifiable {
    case notch
    case pill

    public var id: String { rawValue }
}

/// The user's size choices.
public struct NotchAppearance: Equatable, Sendable, Codable {
    /// How far the shape reaches either side of the camera.
    public var width: Double
    /// Thickness of the compact shape. It never goes below the notch height.
    public var height: Double
    /// Pure black with no shadow or outline, so the shape is indistinguishable from the notch.
    public var pitchBlack: Bool
    /// Small, medium or large. Width and thickness fine-tune on top of it.
    public var size: NotchSize
    public var nookLayout: NookLayout
    public var theme: NotchTheme
    /// Glass only: 0 is clear, 1 fully tinted (darkest, easiest to read over busy windows).
    public var glassTint: Double
    public var externalStyle: ExternalDisplayStyle
    /// Pip: when nothing's happening, the notch grows two small ears with eyes in them.
    public var companion: Bool

    public init(
        width: Double,
        height: Double,
        pitchBlack: Bool = true,
        size: NotchSize = .large,
        nookLayout: NookLayout = .standard,
        theme: NotchTheme = .black,
        glassTint: Double = NotchAppearance.defaultGlassTint,
        externalStyle: ExternalDisplayStyle = .notch,
        companion: Bool = false
    ) {
        self.width = width
        self.height = height
        self.pitchBlack = pitchBlack
        self.size = size
        self.nookLayout = nookLayout
        self.theme = theme
        self.glassTint = glassTint
        self.externalStyle = externalStyle
        self.companion = companion
    }

    public static let standard = NotchAppearance(
        width: 200,
        height: 32,
        pitchBlack: true,
        size: .large
    )

    public static let widthRange: ClosedRange<Double> = 120...420
    public static let heightRange: ClosedRange<Double> = 24...52
    public static let glassTintRange: ClosedRange<Double> = 0...1
    public static let defaultGlassTint = 0.5

    /// Brings every value into its supported range, replacing non-finite values with defaults.
    public func clamped() -> NotchAppearance {
        NotchAppearance(
            width: Self.clamp(width, to: Self.widthRange, fallback: Self.standard.width),
            height: Self.clamp(height, to: Self.heightRange, fallback: Self.standard.height),
            pitchBlack: pitchBlack,
            size: size,
            nookLayout: nookLayout,
            theme: theme,
            glassTint: Self.clamp(glassTint, to: Self.glassTintRange, fallback: Self.defaultGlassTint),
            externalStyle: externalStyle,
            companion: companion
        )
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>, fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
