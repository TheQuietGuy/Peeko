import Foundation

/// The tiles of the launcher grid, in order, each with its keyboard shortcut (⌃⌥ + key).
public enum LauncherItem: String, CaseIterable, Sendable, Identifiable {
    // Things you keep and plan with, a row of the grid.
    case ask
    case files
    case clipboard
    case grab
    case scratchpad
    case reminders
    case calendar
    case timer
    // Sound and the Mac, the second row.
    case nowPlaying
    case captions
    case appVolume
    case inbox
    case arrange
    case weather
    case keepAwake
    case stats
    // Behind More.
    case stopwatch
    case countdowns
    case voiceMemo
    case mirror
    case colors
    case visualizer
    case studio
    case arcade
    case prompter
    case cleaning
    case aiUsage

    public var id: String { rawValue }

    /// The short name shared by the launcher and the editable shortcut area.
    public var title: String {
        switch self {
        case .nowPlaying: "Now Playing"
        case .timer: "Timer"
        case .stopwatch: "Stopwatch"
        case .calendar: "Calendar"
        case .reminders: "Reminders"
        case .clipboard: "Clipboard"
        case .files: "Files"
        case .scratchpad: "Scratchpad"
        case .mirror: "Camera Mirror"
        case .keepAwake: "Keep Awake"
        case .stats: "Stats"
        case .weather: "Weather"
        case .colors: "Colour Picker"
        case .countdowns: "Countdowns"
        case .aiUsage: "AI Agent Usage"
        case .arcade: "Neon Runner"
        case .prompter: "Teleprompter"
        case .studio: "Studio"
        case .visualizer: "Visualizer"
        case .voiceMemo: "Voice Memo"
        case .cleaning: "Clean Keyboard"
        case .appVolume: "App Volume"
        case .ask: "Ask"
        case .captions: "Live Captions"
        case .inbox: "Inbox"
        case .grab: "Screen Grab"
        case .arrange: "Arrange Windows"
        }
    }

    /// One word for the navigation bar, where the current view shows its name.
    public var shortTitle: String {
        switch self {
        case .nowPlaying: "Music"
        case .scratchpad: "Notes"
        case .mirror: "Mirror"
        case .keepAwake: "Awake"
        case .aiUsage: "AI"
        case .reminders: "To-dos"
        case .colors: "Colours"
        case .arcade: "Arcade"
        case .prompter: "Prompter"
        case .visualizer: "Visuals"
        case .voiceMemo: "Memo"
        case .cleaning: "Clean"
        case .appVolume: "Volume"
        case .captions: "Captions"
        case .grab: "Grab"
        case .arrange: "Arrange"
        default: title
        }
    }

    /// The name on a grid tile: the one-word name, so eight fit across.
    public var gridTitle: String {
        switch self {
        case .aiUsage: "AI Usage"
        case .countdowns: "Days Left"
        default: shortTitle
        }
    }

    /// The feature a Home view belongs to, so the navigation bar can name where you are.
    public static func forTab(_ tab: HomeTab, stopwatch: Bool) -> LauncherItem? {
        switch tab {
        case .home, .launcher: nil
        case .tray: .files
        case .clipboard: .clipboard
        case .notes: .scratchpad
        case .mirror: .mirror
        case .timers: stopwatch ? .stopwatch : .timer
        case .calendar: .calendar
        case .reminders: .reminders
        case .stats: .stats
        case .weather: .weather
        case .colors: .colors
        case .countdowns: .countdowns
        case .aiUsage: .aiUsage
        case .arcade: .arcade
        case .prompter: .prompter
        case .studio: .studio
        case .visualizer: .visualizer
        case .appVolume: .appVolume
        case .ask: .ask
        case .captions: .captions
        case .inbox: .inbox
        case .arrange: .arrange
        }
    }

    /// The SF Symbol shared by the launcher and the editable shortcut area.
    public var symbolName: String {
        switch self {
        case .nowPlaying: "music.note"
        case .timer: "timer"
        case .stopwatch: "stopwatch"
        case .calendar: "calendar"
        case .reminders: "checklist"
        case .clipboard: "doc.on.clipboard"
        case .files: "tray.full"
        case .scratchpad: "note.text"
        case .mirror: "web.camera"
        case .keepAwake: "cup.and.saucer"
        case .stats: "gauge.with.dots.needle.33percent"
        case .weather: "cloud.sun"
        case .colors: "eyedropper.halffull"
        case .countdowns: "hourglass"
        case .aiUsage: "sparkles"
        case .arcade: "gamecontroller.fill"
        case .prompter: "text.alignleft"
        case .studio: "pianokeys"
        case .visualizer: "waveform"
        case .voiceMemo: "mic.fill"
        case .cleaning: "keyboard"
        case .appVolume: "speaker.wave.2.fill"
        case .ask: "sparkle.magnifyingglass"
        case .captions: "captions.bubble"
        case .inbox: "bell"
        case .grab: "camera.viewfinder"
        case .arrange: "rectangle.split.2x1"
        }
    }

    /// The letter pressed with Control and Option. Chosen to stay clear of the window
    /// managers' usual Control-Option keys (arrows, C, D, E, F, G, T, U, I, J, K).
    public var key: Character {
        switch self {
        case .nowPlaying: "M"
        case .timer: "R"
        case .stopwatch: "S"
        case .calendar: "A"
        case .reminders: "O"
        case .clipboard: "B"
        case .files: "L"
        case .scratchpad: "N"
        case .mirror: "W"
        case .keepAwake: "Z"
        case .stats: "P"
        case .weather: "H"
        case .colors: "X"
        case .countdowns: "Y"
        case .aiUsage: "U"
        case .arcade: "Q"
        case .prompter: "V"
        // Every letter clear of window managers is taken; digits are free.
        case .studio: "1"
        case .visualizer: "2"
        case .voiceMemo: "3"
        case .cleaning: "4"
        case .appVolume: "5"
        case .ask: "6"
        case .captions: "7"
        case .inbox: "8"
        case .grab: "9"
        case .arrange: "0"
        }
    }

    /// "⌃⌥M", as shown on the tile.
    public var shortcutLabel: String { "⌃⌥" + String(key) }
}
