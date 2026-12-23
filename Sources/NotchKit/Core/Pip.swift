import CoreGraphics
import Foundation

/// Pip: two eyes that live either side of the camera when nothing else is happening, so the
/// notch reads as a small face. Everything here is pure, so it's tested without a screen.
public enum Pip {
    public enum Mood: String, CaseIterable, Equatable, Sendable {
        /// Open eyes that follow the pointer.
        case awake
        /// The pointer is over the notch: eyes widen.
        case curious
        /// Something good just finished (a timer, an assistant, a download): ^ ^ for a moment.
        case happy
        /// Late at night, or you've been away: eyes closed, a small "z".
        case asleep
        /// The Mac is running hot (heavy work): narrowed eyes and a bead of sweat.
        case hot
        /// The battery is nearly empty and not charging: heavy, half-closed eyes.
        case drowsy
        /// You're dragging a file: wide eyes that follow it, since the notch can take it.
        case eager
        /// You've rested the pointer on Pip for a moment: hearts.
        case loved
        /// The charger just went in: a hop and a bolt.
        case perky
        /// Something didn't work (a shortcut failed, the internet dropped): eyes tilt down.
        case sorry
        /// A song is playing and the notch isn't showing it: nods along.
        case grooving
        /// Nothing has happened for a minute: half-lidded, looking about.
        case bored
        /// Freezing where you are: a shiver and a snowflake.
        case chilly
        /// Close to midnight: one eye is already shut.
        case yawning
        /// The timer you just stopped had rung: round eyes.
        case surprised
        /// A meeting is coming up: looks down at where it was announced.
        case expectant
        /// Headphones just connected.
        case tunedIn
        /// Your microphone is muted, which is easy to forget.
        case hushed
        /// You've had a break.
        case refreshed

        /// What Pip is telling you, for Settings.
        public var meaning: String {
            switch self {
            case .awake: "Nothing going on"
            case .curious: "You're close"
            case .happy: "Something finished"
            case .asleep: "Night, or you're away"
            case .hot: "Your Mac is hot"
            case .drowsy: "Battery nearly empty"
            case .eager: "You're dragging a file"
            case .loved: "You're petting Pip"
            case .perky: "Charger plugged in"
            case .sorry: "Something didn't work"
            case .grooving: "Music's on"
            case .bored: "Quiet for a minute"
            case .chilly: "Freezing outside"
            case .yawning: "Almost midnight"
            case .surprised: "Your timer rang"
            case .expectant: "Meeting coming up"
            case .tunedIn: "Headphones on"
            case .hushed: "Microphone muted"
            case .refreshed: "You took a break"
            }
        }
    }

    /// How long the happy face stays after something finishes.
    public static let happyDuration: TimeInterval = 4
    /// Away this long and Pip dozes off.
    public static let awayBeforeSleep: TimeInterval = 5 * 60
    /// Quiet this long and Pip starts looking about.
    public static let quietBeforeBored: TimeInterval = 60
    /// Resting the pointer on Pip this long is petting.
    public static let petAfter: TimeInterval = 1.5

    /// A dragged file and the pointer win (you're right there), then a fresh reaction, then sleep,
    /// then how the Mac is doing, then small talk. Weather and the late hour show for one minute in
    /// fifteen: a glance now and then, not a face stuck all winter.
    /// `keptAwake`: Keep Awake is on, so Pip stays up with the Mac.
    /// Awake, Pip shows how the Mac is doing: hot when macOS says it's under thermal pressure,
    /// drowsy at 15 % battery or less when not charging.
    public static func mood(hovering: Bool, celebratedAt: Date?, now: Date, hour: Int, secondsSinceInput: TimeInterval, keptAwake: Bool = false,
                            hot: Bool = false, batteryLow: Bool = false, reaction: Mood = .happy, draggingFile: Bool = false,
                            hoveredFor: TimeInterval = 0, minute: Int = 1, music: Bool = false, freezing: Bool = false, micMuted: Bool = false) -> Mood {
        if draggingFile { return .eager }
        if hovering { return hoveredFor >= petAfter ? .loved : .curious }
        if let celebratedAt, now.timeIntervalSince(celebratedAt) < happyDuration, now >= celebratedAt { return reaction }
        if micMuted { return .hushed }
        if !keptAwake, (1..<6).contains(hour) || secondsSinceInput >= awayBeforeSleep { return .asleep }
        if hot { return .hot }
        if batteryLow { return .drowsy }
        if !keptAwake, hour == 23 || hour == 0, minute % 15 == 0 { return .yawning }
        if freezing, minute % 15 == 7 { return .chilly }
        if music { return .grooving }
        if !keptAwake, secondsSinceInput >= quietBeforeBored { return .bored }
        return .awake
    }

    /// Asleep to awake (or curious): the moment Pip says welcome back.
    public static func isWakingUp(from old: Mood, to new: Mood) -> Bool {
        old == .asleep && (new == .awake || new == .curious)
    }

    /// Where the eyes look, each axis -1…1 in quarter steps, from the pointer's position relative
    /// to the camera. AppKit coordinates (y up). Pointer below the notch looks down; far left
    /// looks left. The steps mean a still (or barely moving) pointer gives the same answer, so
    /// the eyes don't re-animate, and the Mac isn't woken, twice a second for nothing.
    public static func gaze(pointer: CGPoint, camera: CGPoint, screenWidth: CGFloat) -> CGVector {
        guard screenWidth > 0 else { return .zero }
        let dx = (pointer.x - camera.x) / (screenWidth / 2)
        let dy = (camera.y - pointer.y) / 400
        return CGVector(dx: clamp(dx), dy: clamp(dy))
    }

    /// Where bored eyes wander: a new spot every six seconds, the same for both eyes.
    public static func wander(at now: Date) -> CGVector {
        let spots: [CGVector] = [.init(dx: -1, dy: 0), .init(dx: 0, dy: 0.5), .init(dx: 1, dy: 0), .init(dx: 0.5, dy: -0.5), .zero]
        return spots[Int((now.timeIntervalSinceReferenceDate / 6).rounded(.down)) % spots.count]
    }

    /// Seconds until the next blink: a little irregular, like a real one, but deterministic per
    /// blink so it's testable. 2.5…6 s.
    public static func blinkInterval(seed: Int) -> TimeInterval {
        let mixed = UInt64(truncatingIfNeeded: seed &* 2_654_435_761) % 1000
        return 2.5 + 3.5 * Double(mixed) / 999
    }

    private static func clamp(_ value: CGFloat) -> CGFloat { (min(1, max(-1, value)) * 4).rounded() / 4 }
}
