import Foundation

/// A live activity that can sit in the pill. Order of cases is not meaningful; use `priority`.
public enum ActivityKind: String, CaseIterable, Sendable, Codable, Hashable {
    case call
    case timer
    case stopwatch
    case nowPlaying
    /// Files downloading into Downloads, with how far along they are.
    case download
    /// Memory and CPU, when Stats is on and nothing else is happening. Shares the notch only
    /// with AI usage: any other activity replaces it.
    case stats
    /// The lowest AI agent limit left, when its tile is on and nothing else is happening. Like
    /// Stats, any other activity replaces it.
    case aiUsage
    /// Live Captions is listening: the latest words hang under the notch.
    case captions
    /// A script's card that's still going.
    case card

    /// Its name, for help tags and VoiceOver.
    public var title: String {
        switch self {
        case .call: String(localized: "Call")
        case .timer: String(localized: "Timer")
        case .stopwatch: String(localized: "Stopwatch")
        case .nowPlaying: String(localized: "Now Playing")
        case .download: String(localized: "Downloads")
        case .stats: String(localized: "Stats")
        case .aiUsage: String(localized: "AI Agent Usage")
        case .captions: String(localized: "Live Captions")
        case .card: String(localized: "Live Card")
        }
    }

    /// Lower comes first.
    public var priority: Int {
        switch self {
        // You just switched them on, to read them.
        case .captions: 0
        case .call: 1
        case .timer: 2
        case .stopwatch: 3
        case .nowPlaying: 4
        case .download: 5
        case .card: 6
        case .stats: 7
        case .aiUsage: 8
        }
    }
}

/// A short system event, shown briefly like the iPhone's charging or AirPods alerts.
public enum IslandAlert: Equatable, Sendable {
    case charging(level: Int, isCharging: Bool)
    case lowBattery(level: Int)
    /// `battery` arrives a moment after connecting, when the device reports it.
    case headphones(name: String, symbol: String, battery: Int? = nil)
    case timerFinished
    /// Shown once on first launch, so a new user sees where the app lives.
    case welcome
    /// Volume or brightness changed. `value` is 0…1.
    case level(LevelKind, value: Double, muted: Bool)
    /// A calendar event is about to start. `join` is its video call link, when it has one.
    case upcomingEvent(title: String, minutes: Int, join: URL? = nil)
    /// A shortcut run from the notch finished.
    case shortcut(name: String, succeeded: Bool)
    /// A file finished downloading into Downloads.
    case download(URL)
    /// A new version of the app is out.
    case updateAvailable(version: String)
    /// A coding assistant wants to use a tool and is waiting for Allow or Deny.
    case agentRequest(AgentRequest)
    /// A coding assistant finished its work.
    case agentFinished(agent: String, project: String)
    /// You're back after a break: what you were doing, one click from carrying on.
    case pickUp(PickUpSpot)
    /// The internet went away, or came back.
    case network(online: Bool)
    /// Time to look at something far away for a moment.
    case restEyes
    /// An app you chose was hidden during a focus session.
    case hiddenApp(name: String, id: String)
    /// The keyboard is locked so it can be wiped.
    case cleaning(until: Date)

    /// What VoiceOver says when the alert appears; nil for volume and brightness, which the
    /// system already speaks.
    public var announcement: String? {
        switch self {
        case .charging(let level, let isCharging): isCharging ? String(localized: "Charging, \(level) percent") : String(localized: "Not charging, \(level) percent")
        case .lowBattery(let level): String(localized: "Low battery, \(level) percent")
        case .headphones(let name, _, let battery): battery.map { String(localized: "\(name) connected, \($0) percent") } ?? String(localized: "\(name) connected")
        case .timerFinished: String(localized: "Timer finished")
        case .welcome: nil
        case .level: nil
        case .upcomingEvent(let title, let minutes, _): String(localized: "\(title) starts in \(minutes) minutes")
        case .shortcut(let name, let succeeded): succeeded ? String(localized: "\(name) done") : String(localized: "\(name) failed")
        case .download(let url): String(localized: "Downloaded \(url.lastPathComponent)")
        case .updateAvailable(let version): String(localized: "Version \(version) is available")
        case .agentRequest(let request): String(localized: "Permission request: \(request.title)")
        case .agentFinished(let agent, let project): String(localized: "\(agent) finished in \(project)")
        case .pickUp(let spot): String(localized: "You were in \(spot.app). Click to carry on.")
        case .network(let online): online ? String(localized: "Back online") : String(localized: "No internet")
        case .restEyes: String(localized: "Rest your eyes. Look far away for 20 seconds.")
        case .hiddenApp(let name, _): String(localized: "\(name) is hidden until your focus session ends")
        case .cleaning: String(localized: "Keyboard locked for a minute. Click Unlock to stop.")
        }
    }

    public enum LevelKind: String, Sendable, Hashable {
        case volume
        case brightness
    }

    /// Alerts of the same kind replace each other instead of queueing.
    public enum Kind: Hashable, Sendable {
        case power
        case headphones
        case timer
        case app
        case level
        case calendar
        case shortcut
        case download
        case update
        case agent
        case agentFinished
        case pickUp
        case network
        case restEyes
        case hiddenApp
        case cleaning
    }

    public var kind: Kind {
        switch self {
        case .charging, .lowBattery: .power
        case .headphones: .headphones
        case .timerFinished: .timer
        case .welcome: .app
        case .level: .level
        case .upcomingEvent: .calendar
        case .shortcut: .shortcut
        case .download: .download
        case .updateAvailable: .update
        case .agentRequest: .agent
        case .agentFinished: .agentFinished
        case .pickUp: .pickUp
        case .network: .network
        case .restEyes: .restEyes
        case .hiddenApp: .hiddenApp
        case .cleaning: .cleaning
        }
    }

    /// How long the alert stays. "Timer done" waits for the user, but clears itself after
    /// ten minutes so an unattended Mac isn't left with the notch expanded.
    public var displayDuration: TimeInterval {
        switch self {
        case .charging: 3
        case .lowBattery: 4
        case .headphones: 3
        case .timerFinished: 600
        case .welcome: 4
        case .level: 1.6
        case .upcomingEvent: 8
        case .shortcut: 2.5
        case .download: 5
        case .updateAvailable: 6
        // The request answers itself (back to the assistant's own prompt) a little earlier.
        case .agentRequest: 125
        case .agentFinished: 4
        case .pickUp: 8
        case .network: 4
        case .restEyes: 20
        case .hiddenApp: 5
        case .cleaning: KeyboardLock.duration
        }
    }

    /// Urgent alerts interrupt an expanded view; the rest wait for it to close.
    public var isUrgent: Bool {
        usesExpandedLayout
    }

    /// Opens the notch fully, with buttons, instead of a short pill.
    public var usesExpandedLayout: Bool {
        switch self {
        case .timerFinished, .agentRequest, .cleaning: true
        default: false
        }
    }

    /// Feedback for something the user just did (volume keys): shown at once, never queued
    /// behind other alerts, and dropped rather than replayed if something urgent takes over.
    public var isInstant: Bool {
        if case .level = self { return true }
        return false
    }
}

/// The views that share the Home nook: the tabs (Home, Tray, Clipboard), the launcher grid, and
/// the views opened from it or from Home's widgets, which show a back button instead of the tabs.
public enum HomeTab: String, CaseIterable, Sendable, Codable, Hashable {
    case home
    case tray
    case clipboard
    case notes
    case mirror
    case timers
    case calendar
    case reminders
    /// Memory, CPU, disk and network.
    case stats
    /// Now, the next hours and the week, for your city.
    case weather
    /// Pick a colour anywhere on screen; recent ones, ready to copy.
    case colors
    /// Days left until exams, deadlines and trips.
    case countdowns
    /// AI agent subscription and rate limit usage tracking.
    case aiUsage
    /// Neon Runner, the one-button game.
    case arcade
    /// Your Notes, large and scrolling, to read from on a call.
    case prompter
    /// A synth to play, a drum machine, a tuner and a metronome.
    case studio
    /// What your Mac is playing, drawn large, in a style you pick.
    case visualizer
    /// Each app playing sound, with its own volume.
    case appVolume
    /// Type anything: a tool, an app, a sum, a timer, a question.
    case ask
    /// What the Mac plays or the microphone hears, as words.
    case captions
    /// Notifications you may have missed, and cards from your scripts.
    case inbox
    /// Puts the window in front in a half, a quarter or a third of the screen.
    case arrange
    /// The grid of everything the notch can do. Its Edit button picks the shortcuts beside Home.
    case launcher

    /// The live activity this panel is the opened view of.
    public var liveActivity: ActivityKind? {
        switch self {
        case .stats: .stats
        case .aiUsage: .aiUsage
        case .captions: .captions
        case .inbox: .card
        default: nil
        }
    }

    /// Shown in the tab bar beside the camera. Stats is one too: it opens like Files, with the
    /// shortcuts still showing, rather than as a panel with a back button.
    public var isTab: Bool {
        self == .home || self == .tray || self == .clipboard || self == .stats
    }

    /// Shows a back button and its name in place of the tab bar.
    public var isPanel: Bool {
        !isTab && self != .launcher
    }
}

public enum ExpandTarget: Equatable, Sendable {
    case activity(ActivityKind)
    case nook(HomeTab)

    public init(_ tab: HomeTab) {
        self = .nook(tab)
    }

    public static let home = ExpandTarget.nook(.home)
    public static let tray = ExpandTarget.nook(.tray)
    public static let clipboard = ExpandTarget.nook(.clipboard)
    public static let notes = ExpandTarget.nook(.notes)
    public static let mirror = ExpandTarget.nook(.mirror)
    public static let aiUsage = ExpandTarget.nook(.aiUsage)
}

/// Everything the pill can look like at a given moment.
public enum IslandPresentation: Equatable, Sendable {
    /// Retracted into the notch (or gone). `peek` shows a small droplet while the notch is hovered.
    case hidden(peek: Bool)
    /// An empty pill, shown when "show when idle" is on or the appearance settings are open.
    case idle
    case compact(primary: ActivityKind, secondary: ActivityKind?)
    case expanded(ActivityKind)
    /// Home, its tabs (Tray, Clipboard, Notes, Mirror) and its panels, in one fixed-size nook.
    case nook(HomeTab)
    case alert(IslandAlert)
    case drop(targeted: Bool)

    public static let home = IslandPresentation.nook(.home)
    public static let tray = IslandPresentation.nook(.tray)
    public static let clipboard = IslandPresentation.nook(.clipboard)
    public static let notes = IslandPresentation.nook(.notes)
    public static let mirror = IslandPresentation.nook(.mirror)
    public static let aiUsage = IslandPresentation.nook(.aiUsage)

    public var isExpandedFamily: Bool {
        switch self {
        case .expanded, .nook, .alert, .drop: true
        case .hidden, .idle, .compact: false
        }
    }

    /// Which Home tab this is, if it is one.
    public var homeTab: HomeTab? {
        if case .nook(let tab) = self { return tab }
        return nil
    }

    public var isHidden: Bool {
        if case .hidden = self { return true }
        return false
    }

    public var isVisible: Bool {
        if case .hidden = self { return false }
        return true
    }

    /// The idle or compact pill: small, clickable, and lifts slightly on hover.
    public var isRestingPill: Bool {
        switch self {
        case .idle, .compact: true
        default: false
        }
    }

    /// Nothing is going on, so Pip can sit on the notch.
    public var isPipResting: Bool {
        switch self {
        case .hidden, .idle: true
        default: false
        }
    }

    /// Changes in this value are shape changes worth a liquid pulse (appear, disappear, split).
    public var topology: Topology {
        switch self {
        case .hidden(let peek): Topology(visible: false, peek: peek, split: false)
        case .compact(_, let secondary): Topology(visible: true, peek: false, split: secondary != nil)
        default: Topology(visible: true, peek: false, split: false)
        }
    }

    public struct Topology: Hashable, Sendable {
        public var visible: Bool
        public var peek: Bool
        public var split: Bool
    }

    /// The song is what's on show: its activity beside the camera, or the open music view.
    public var showsMusic: Bool {
        switch self {
        case .compact(.nowPlaying, _), .expanded(.nowPlaying): true
        default: false
        }
    }
}

public struct PresentationInput: Equatable, Sendable {
    public var activeActivities: Set<ActivityKind>
    public var preferredPrimary: ActivityKind?
    public var alert: IslandAlert?
    public var expandTarget: ExpandTarget?
    public var isFileDragNear: Bool
    public var isDropTargeted: Bool
    public var showWhenIdle: Bool
    public var isHoveringNotch: Bool
    public var isPreviewing: Bool

    public init(
        activeActivities: Set<ActivityKind> = [],
        preferredPrimary: ActivityKind? = nil,
        alert: IslandAlert? = nil,
        expandTarget: ExpandTarget? = nil,
        isFileDragNear: Bool = false,
        isDropTargeted: Bool = false,
        showWhenIdle: Bool = false,
        isHoveringNotch: Bool = false,
        isPreviewing: Bool = false
    ) {
        self.activeActivities = activeActivities
        self.preferredPrimary = preferredPrimary
        self.alert = alert
        self.expandTarget = expandTarget
        self.isFileDragNear = isFileDragNear
        self.isDropTargeted = isDropTargeted
        self.showWhenIdle = showWhenIdle
        self.isHoveringNotch = isHoveringNotch
        self.isPreviewing = isPreviewing
    }
}

public enum PresentationResolver {
    /// Activities in display order: the user's swipe choice first, then by priority.
    public static func ordered(_ active: Set<ActivityKind>, preferred: ActivityKind?) -> [ActivityKind] {
        let byPriority = active.sorted { $0.priority < $1.priority }
        guard let preferred, active.contains(preferred) else { return byPriority }
        return [preferred] + byPriority.filter { $0 != preferred }
    }

    /// The activity a swipe brings to the front. Steps through the priority order and wraps,
    /// so repeated swipes visit every activity.
    public static func nextPrimary(_ active: Set<ActivityKind>, current: ActivityKind?, forward: Bool) -> ActivityKind? {
        let byPriority = active.sorted { $0.priority < $1.priority }
        guard byPriority.count > 1 else { return nil }
        let index = current.flatMap { byPriority.firstIndex(of: $0) } ?? 0
        let step = forward ? 1 : byPriority.count - 1
        return byPriority[(index + step) % byPriority.count]
    }

    /// Drag beats alerts, alerts beat the expanded view, then activities by priority, then idle.
    public static func resolve(_ input: PresentationInput) -> IslandPresentation {
        if input.isFileDragNear || input.isDropTargeted {
            return .drop(targeted: input.isDropTargeted)
        }
        if let alert = input.alert {
            return .alert(alert)
        }
        switch input.expandTarget {
        case .nook(let tab):
            return .nook(tab)
        case .activity(let kind) where input.activeActivities.contains(kind):
            return .expanded(kind)
        default:
            break
        }
        let ordered = ordered(input.activeActivities, preferred: input.preferredPrimary)
        if let primary = ordered.first {
            return .compact(primary: primary, secondary: ordered.dropFirst().first)
        }
        if input.showWhenIdle || input.isPreviewing {
            return .idle
        }
        return .hidden(peek: input.isHoveringNotch)
    }
}
