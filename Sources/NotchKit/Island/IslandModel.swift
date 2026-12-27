import AppKit
import Observation
import SwiftUI
import os

/// The single source of truth for what the pill shows and how it reacts.
@MainActor
@Observable
public final class IslandModel {
    public let settings: SettingsStore
    public let nowPlaying: NowPlayingService
    public let timer: TimerService
    public let calls: CallMonitor
    public let power: PowerMonitor
    public let audioRoute: AudioRouteMonitor
    public let tray: TrayStore
    public let calendar: CalendarService
    public let shortcuts: ShortcutsService
    public let levels: LevelMonitor
    public let clipboard: ClipboardMonitor
    public let lyrics = LyricsService()
    public let listenBrainz = ListenBrainz()
    let pickUp = PickUpService()
    @ObservationIgnored private var pickUpSawCall = false
    public let notes: NotesStore
    public let stopwatch: StopwatchService
    public let keepAwake = KeepAwakeService()
    public let microphone = MicrophoneMute()
    public let downloads: DownloadsWatcher
    public let downloadProgress = DownloadProgressMonitor()
    /// Permission requests from coding assistants.
    public let agents = AgentBridge()
    public let reminders = RemindersService()
    public let stats = StatsService()
    public let weather = WeatherService()
    public let location = LocationService()
    public let todos: TodoStore
    public let picks: PicksStore
    /// Countdowns' add form is open, so the panel takes the keyboard.
    public var isAddingCountdown = false { didSet { syncEscape() } }
    /// The tray's tools are open on some files (or on text, with none), and which one is picked.
    public var toolbox: Toolbox? { didSet { syncEscape() } }

    public struct Toolbox: Equatable, Sendable {
        public var urls: [URL]
        public var tool: FileTool?
        public var values: [String] = []

        public init(urls: [URL]) { self.urls = urls }

        /// The picked tool has something to type into.
        public var needsKeyboard: Bool { tool?.fields(for: urls).contains { $0.options.isEmpty } ?? false }
    }

    /// Shows the tools for these files, or for text when there are none.
    public func openToolbox(_ urls: [URL]) {
        tray.clearToolResult()
        toolbox = Toolbox(urls: urls)
    }

    /// Picks a tool: one with nothing to ask runs straight away.
    public func pick(_ tool: FileTool) {
        guard let urls = toolbox?.urls else { return }
        if tool == .pickColor { toolbox = nil; pickColor(); return }
        tray.clearToolResult()
        toolbox?.tool = tool
        toolbox?.values = tool.fields(for: urls).map(\.initial)
        if toolbox?.values.isEmpty == true { tray.run(tool, on: urls) }
    }
    @ObservationIgnored private let colorSampler = NSColorSampler()
    public let aiUsage: AIUsageService
    /// Speakers, headphones and displays the Mac can play through, for the music view's picker.
    public let audioOutput = AudioOutputService()
    public let appVolumes: AppVolumeService
    public let captions = LiveCaptions()
    public let ask = AskSession()
    public let inbox = NotificationInbox()
    public let cards: ScriptCards
    public let arranger = WindowArranger()
    /// Levels for the music bars, while Live music bars is on and something plays.
    public let spectrum = AudioSpectrumAnalyzer(publishEvery: 2)
    /// The Visualizer page's 32 bands, from the same measurement.
    public let wideSpectrum = AudioSpectrumAnalyzer(barCount: FFTProcessor.wideBands.count)
    /// Goes up by one on every beat heard; the notch bumps when it changes.
    public private(set) var beatCount = 0
    /// The tempo and key of what's playing, once they're clear.
    public private(set) var songBPM: Int?
    public private(set) var songKey: (key: MusicKey, confidence: Double)?
    @ObservationIgnored private var beats = BeatDetector()
    @ObservationIgnored private var keyGuess = KeyDetector()
    /// The studio's sound, the tuner's ear and the voice memo recorder.
    public let studio = StudioEngine()
    public let tuner = TunerListener()
    public let memo = VoiceMemoRecorder()
    /// Which of the studio's four tools is showing.
    public var studioMode: StudioMode = .synth
    /// The synth follows the key of the song playing ("Jam along").
    public var jamAlong = false { didSet { syncJamAlong() } }
    /// Generative ambient music from the synth, a slow pentatonic drift.
    public private(set) var isDreaming = false
    @ObservationIgnored private var dreamTask: Task<Void, Never>?
    @ObservationIgnored private var heardSong: String?
    /// A text field in the open nook has the keyboard (Notes or a new to-do in the elongated
    /// layout). The notch stays open while you type, even if the pointer wanders off.
    public var isTypingInNook = false
    /// What you're about to do, typed in the Stopwatch panel before Start.
    public var anchorDraft = ""
    /// Clipboard's search field is open, so the notch takes the keyboard for it.
    public var isSearchingClipboard = false { didSet { syncEscape() } }
    /// The grid is picking the shortcuts beside Home (started by holding a tile). Ends when
    /// anything else opens or the notch closes.
    public var isEditingShortcuts = false
    public let hotKeys = HotKeys()
    @ObservationIgnored private let network = NetworkMonitor()
    @ObservationIgnored let focusGuard = FocusGuard()
    @ObservationIgnored private let keyboardLock = KeyboardLock()
    @ObservationIgnored private var breakTask: Task<Void, Never>?
    @ObservationIgnored private var nudgeMinutes = 0
    public let updater = Updater()
    let camera = CameraAccess()

    /// What the Timer panel starts, and the minutes picked on its ruler.
    public var timerPanelMode: TimerPanelMode = .timer
    public var timerPanelMinutes = 15
    public var focusPanelMinutes: Int

    /// The display you're using: where things open and the pointer is tracked. With "All
    /// displays" the other screens show the same activities but nothing opened.
    public var screen: ScreenMetrics = .sample
    public private(set) var activeDisplayID: UInt32 = 0
    public private(set) var alerts = AlertQueue() {
        didSet {
            // VoiceOver hears what appeared, since the notch never takes focus.
            guard alerts.current != oldValue.current, let text = alerts.current?.announcement, let app = NSApp else { return }
            NSAccessibility.post(element: app, notification: .announcementRequested,
                                 userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
    }
    public private(set) var expandTarget: ExpandTarget? {
        // Stats reads more while its panel is open, and starts reading when it's opened from the
        // grid while something else is in the notch.
        didSet {
            if expandTarget != oldValue {
                syncStatsSampling()
                syncEscape()
            }
        }
    }
    public private(set) var preferredPrimary: ActivityKind?
    public private(set) var isHoveringPill = false
    public private(set) var isHoveringNotch = false
    /// When something good last finished, so Pip can smile once the alert has gone.
    public private(set) var pipCelebratedAt: Date?
    /// The face for it: happy, unless something else happened.
    public private(set) var pipReaction = Pip.Mood.happy
    /// A file is being dragged somewhere on screen, not yet near the notch: Pip looks up.
    public private(set) var isDraggingFile = false
    @ObservationIgnored private var isGrabbing = false
    @ObservationIgnored let focusSound = FocusSound()
    public private(set) var isFileDragNear = false
    public var isDropTargeted = false
    /// Which half of the drop target the files are over.
    public private(set) var targetedZone: DropZone?
    /// True while the user drags a file out of the tray, so it isn't mistaken for a new drop.
    public var isDraggingFromTray = false
    /// A document window is moving, rather than a native pasteboard file drag.
    public var isDocumentWindowDrag = false
    /// The notch is tucked away (an app is full screen) or the display sleeps: nothing that
    /// only draws, like the music bars, needs to run.
    public var isHiddenForFullScreen: Bool { hiddenDisplays.contains(activeDisplayID) }
    /// Displays whose notch is tucked away for a full-screen app.
    public var hiddenDisplays: Set<UInt32> = []
    /// Bumps when the pointer moves (at most four times a second), so Pip looks again.
    public private(set) var pointerGlance = 0
    @ObservationIgnored private var barsStopTask: Task<Void, Never>?
    /// Running while the listener rests because it heard only silence.
    @ObservationIgnored private var barsRestTask: Task<Void, Never>?
    @ObservationIgnored private var barsSilence = SilenceWatch()
    @ObservationIgnored private var framesHeard = 0
    @ObservationIgnored private var lastPointerGlance = Date.distantPast
    private var displaysAsleep = false
    private var screenLocked = false
    /// Nobody can see the island right now (tucked away for full screen, display asleep, or
    /// the Mac locked): Pip stops blinking. The Lock Screen notch has its own window, so the
    /// music bars keep their own rule.
    public var isOutOfSight: Bool { isHiddenForFullScreen || displaysAsleep || screenLocked }

    public typealias DropZone = FileDropDestination
    /// True while the Appearance settings are open, so the pill shows for live preview.
    public var isPreviewing = false

    /// Asks the app to open the settings window.
    @ObservationIgnored public var onOpenSettings: (() -> Void)?
    /// Asks the app to open a specific Settings tab.
    @ObservationIgnored public var onOpenSettingsTab: ((SettingsWindowController.Tab) -> Void)?
    /// Asks the app to open Settings at Software Update, where updates are installed.
    @ObservationIgnored public var onOpenSoftwareUpdate: (() -> Void)?

    public func openSettings(_ tab: SettingsWindowController.Tab? = nil) {
        if let tab {
            onOpenSettingsTab?(tab)
        } else {
            onOpenSettings?()
        }
    }

    @ObservationIgnored private let alarm = AlarmSound()
    @ObservationIgnored private let audioTap = SystemAudioTap()
    @ObservationIgnored private var alertTask: Task<Void, Never>?
    @ObservationIgnored private var collapseTask: Task<Void, Never>?
    @ObservationIgnored private var hoverExpandTask: Task<Void, Never>?
    /// What the pending hover opens, so moving from the shape onto the bubble switches it.
    @ObservationIgnored private var hoverExpandTarget: ExpandTarget?
    /// On a display without a notch, shows the notch once the pointer has rested on its spot.
    @ObservationIgnored private var revealTask: Task<Void, Never>?
    /// Auto-collapse only starts once the pointer has been inside the expanded pill, so opening
    /// it from the menu bar doesn't collapse it while the pointer travels over.
    @ObservationIgnored private var pointerEnteredExpanded = false
    @ObservationIgnored private let log = Logger(subsystem: Log.subsystem, category: "island")

    public init(
        settings: SettingsStore,
        nowPlaying: NowPlayingService = NowPlayingService(),
        timer: TimerService = TimerService(),
        calls: CallMonitor = CallMonitor(),
        power: PowerMonitor = PowerMonitor(),
        audioRoute: AudioRouteMonitor = AudioRouteMonitor(),
        tray: TrayStore = TrayStore(),
        calendar: CalendarService = CalendarService(),
        shortcuts: ShortcutsService = ShortcutsService(),
        levels: LevelMonitor = LevelMonitor(),
        clipboard: ClipboardMonitor = ClipboardMonitor(),
        notes: NotesStore = NotesStore(),
        stopwatch: StopwatchService = StopwatchService(),
        downloads: DownloadsWatcher = DownloadsWatcher(),
        todos: TodoStore = TodoStore(),
        picks: PicksStore = PicksStore(),
        aiUsage: AIUsageService? = nil,
        appVolumes: AppVolumeService? = nil,
        cards: ScriptCards = ScriptCards()
    ) {
        self.settings = settings
        self.picks = picks
        self.nowPlaying = nowPlaying
        self.timer = timer
        self.calls = calls
        self.power = power
        self.audioRoute = audioRoute
        self.tray = tray
        self.calendar = calendar
        self.shortcuts = shortcuts
        self.levels = levels
        self.clipboard = clipboard
        self.notes = notes
        self.stopwatch = stopwatch
        self.downloads = downloads
        self.todos = todos
        self.aiUsage = aiUsage ?? AIUsageService(defaults: settings.defaults)
        self.appVolumes = appVolumes ?? AppVolumeService()
        self.cards = cards
        captions.language = settings.captionsLanguage
        focusPanelMinutes = settings.focusMinutes

        calendar.onReminder = { [weak self] event in
            guard let self, self.settings.calendarEnabled else { return }
            let minutes = max(0, Int((event.start.timeIntervalSinceNow / 60).rounded()))
            self.receive(.upcomingEvent(title: event.title, minutes: minutes, join: event.joinURL))
        }
        shortcuts.onFinish = { [weak self] name, succeeded in
            self?.receive(.shortcut(name: name, succeeded: succeeded))
        }
        levels.onChange = { [weak self] kind, value, muted in
            guard let self, self.settings.levelsEnabled else { return }
            // While an expanded view is open, it stays put; the system indicator still shows.
            guard self.expandTarget == nil else { return }
            self.receive(.level(kind, value: value, muted: muted))
        }

        timer.onFinish = { [weak self] in self?.timerDidFinish() }
        downloads.onFinished = { [weak self] url in
            // What the tray's tools save into Downloads isn't a download.
            guard let self, !self.tray.files.contains(where: { $0.path == url.path }) else { return }
            self.receive(.download(url))
        }
        cards.onFinish = { [weak self] card in self?.receive(.shortcut(name: card.title, succeeded: card.outcome == .done)) }
        hotKeys.onPress = { [weak self] item in self?.open(item) }
        hotKeys.onEscape = { [weak self] in self?.collapse() }
        weather.locate = { [location] in await location.currentPlace() }
        // The permission dialog closes the notch; reopen it on the calendar so the user sees it worked.
        calendar.onGranted = { [weak self] in self?.showTab(.calendar) }
        reminders.onGranted = { [weak self] in self?.showTab(.reminders) }
        updater.onAvailable = { [weak self] release in self?.receive(.updateAvailable(version: release.version.description)) }
        updater.isBusy = { [weak self] in
            guard let self else { return false }
            return !self.agents.pending.isEmpty || self.timer.isActive || self.stopwatch.isActive || self.calls.session != nil
                || self.captions.isOn || self.memo.isRecording || self.tray.isWorking
        }
        power.onAlert = { [weak self] alert in
            guard let self else { return }
            // Keep Awake lets the Mac sleep again once its own battery runs low (20 %, and 10 %).
            if case .lowBattery = alert, self.keepAwake.isOn { self.keepAwake.turnOff() }
            self.receive(alert)
        }
        network.onChange = { [weak self] online in self?.receive(.network(online: online)) }
        focusGuard.hidden = { [weak self] in
            guard let self, let timer = self.timer.timer, timer.mode == .focus, timer.isRunning else { return [] }
            return self.settings.focusHiddenApps
        }
        focusGuard.onHide = { [weak self] name, id in self?.receive(.hiddenApp(name: name, id: id)) }
        audioRoute.onAlert = { [weak self] alert in self?.receive(alert) }
        nowPlaying.lingerDuration = settings.pausedMediaLinger
        nowPlaying.appFilter = settings.mediaAppFilter
        nowPlaying.onAppSeen = { [weak self] identifier in self?.settings.noteMediaApp(identifier) }
        agents.onChange = { [weak self] in self?.syncAgentAlert() }
        agents.onFinished = { [weak self] kind, project in
            guard let self, self.settings.agentFinishedAlerts else { return }
            self.receive(.agentFinished(agent: kind.displayName, project: project))
        }
        observeActivities()
        observeSettings()
        observeLyrics()
        observeScrobbles()
        observePickUp()
        observeFocusSound()
        // Set once, before the tap ever starts: its audio queue reads it.
        audioTap.onLevels = { [weak self] frame in
            Task { @MainActor [weak self] in
                guard let self, self.audioTap.isRunning else { return }
                self.hear(frame)
            }
        }
        observeMusicBars()
        let workspace = NSWorkspace.shared.notificationCenter
        for (name, asleep) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false)] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.displaysAsleep = asleep }
            }
        }
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            DistributedNotificationCenter.default().addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.screenLocked = locked }
            }
        }
    }

    public func startServices() {
        nowPlaying.start()
        calls.start()
        power.start()
        // Off unless asked for: macOS already shows AirPods connecting; ours adds the battery.
        if settings.headphoneAlertsEnabled { audioRoute.start() }
        calendar.start()
        levels.start()
        audioOutput.start()
        clipboard.readsTextInImages = settings.clipboardReadsImages
        clipboard.setLimit(settings.clipboardLimit)
        if settings.clipboardEnabled { clipboard.start() }
        syncMusicBars()
        syncAIUsageRefreshes()
        if settings.downloadsEnabled {
            downloads.start()
            downloadProgress.start()
        }
        agents.enabledKinds = settings.agentApprovals
        agents.watchesTranscripts = settings.agentWatchesTranscript
        if settings.agentApprovalsEnabled {
            agents.start()
            refreshAgentHooks()
        }
        microphone.start()
        focusGuard.start()
        if settings.networkAlertsEnabled { network.start() }
        syncBreakNudge()
        if settings.remindersEnabled { reminders.start() }
        syncStatsSampling()
        syncWeather()
        if settings.inboxEnabled { inbox.start() }
        if settings.cardsEnabled { cards.start() }
        if settings.keyboardShortcutsEnabled { hotKeys.register() }
        updater.installsAutomatically = settings.checksForUpdates && settings.installsUpdatesAutomatically
        if settings.checksForUpdates { updater.startAutomaticChecks() }
        if !settings.hasShownWelcome {
            settings.hasShownWelcome = true
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.receive(.welcome)
            }
        }
    }

    public func stopServices() {
        nowPlaying.stop()
        calls.stop()
        power.stop()
        audioRoute.stop()
        calendar.stop()
        levels.stop()
        audioOutput.stop()
        clipboard.stop()
        downloads.stop()
        downloadProgress.stop()
        agents.stop()
        microphone.stop()
        focusGuard.stop()
        network.stop()
        breakTask?.cancel()
        nudgeMinutes = 0
        keyboardLock.unlock()
        reminders.stop()
        stats.stop()
        aiUsage.stopAutomaticRefreshes()
        audioTap.stop()
        // Every app plays at its own volume again.
        appVolumes.stop()
        captions.stop()
        inbox.stop()
        cards.stop()
        spectrum.reset()
        hotKeys.unregister()
        updater.stopAutomaticChecks()
        keepAwake.turnOff()
        notes.save()
        // Closes the file: a memo cut off by quitting can't be opened.
        memo.stop()
        alarm.stop()
    }

    // MARK: Derived state

    public var engine: LayoutEngine {
        engine(for: screen)
    }

    public func engine(for metrics: ScreenMetrics) -> LayoutEngine {
        LayoutEngine(screen: metrics, appearance: settings.appearance)
    }

    /// Makes a display the one you're using. Ignored while something is open elsewhere, so a
    /// view never jumps screens under you; it switches once that closes.
    @discardableResult
    public func activate(display id: UInt32, metrics: ScreenMetrics) -> Bool {
        if id == activeDisplayID {
            if screen != metrics { screen = metrics }
            return true
        }
        guard expandTarget == nil, !isFileDragNear, !isDropTargeted, !isDocumentWindowDrag else { return false }
        cancelReveal()
        setHovering(pill: false, notch: false)
        activeDisplayID = id
        screen = metrics
        return true
    }

    /// The only display there is (every mode except "All displays"): always the one in use.
    public func useOnly(display id: UInt32, metrics: ScreenMetrics) {
        if activeDisplayID != id { activeDisplayID = id }
        if screen != metrics { screen = metrics }
    }

    /// What a display shows: everything on the one you're using; on the others the same
    /// activities and alerts, but nothing opened, dragged or hovered.
    public func presentation(onDisplay id: UInt32) -> IslandPresentation {
        if id == activeDisplayID { return presentation }
        return PresentationResolver.resolve(PresentationInput(
            activeActivities: activeActivities,
            preferredPrimary: preferredPrimary,
            alert: alerts.current,
            showWhenIdle: settings.showWhenIdle,
            isPreviewing: isPreviewing
        ))
    }

    public func layout(onDisplay id: UInt32, metrics: ScreenMetrics) -> IslandLayout {
        if id == activeDisplayID { return layout }
        return engine(for: metrics).layout(for: presentation(onDisplay: id), home: homeContent, hovering: false)
    }

    public var activeActivities: Set<ActivityKind> {
        var active = Set<ActivityKind>()
        if settings.callsEnabled, calls.session != nil { active.insert(.call) }
        if settings.timerEnabled, timer.isActive { active.insert(.timer) }
        if settings.timerEnabled, stopwatch.isActive { active.insert(.stopwatch) }
        if settings.nowPlayingEnabled, nowPlaying.isActivityVisible { active.insert(.nowPlaying) }
        if settings.downloadsEnabled, !downloadProgress.items.isEmpty { active.insert(.download) }
        if captions.isOn { active.insert(.captions) }
        if cards.running != nil { active.insert(.card) }
        // Stats and AI usage fill the notch only when nothing else is happening.
        if active.isEmpty {
            if settings.statsEnabled { active.insert(.stats) }
            if settings.aiUsageLive { active.insert(.aiUsage) }
        }
        return active
    }

    public var presentation: IslandPresentation {
        PresentationResolver.resolve(PresentationInput(
            activeActivities: activeActivities,
            preferredPrimary: preferredPrimary,
            alert: alerts.current,
            expandTarget: expandTarget,
            isFileDragNear: acceptsFileDrops && isFileDragNear,
            isDropTargeted: acceptsFileDrops && isDropTargeted,
            showWhenIdle: settings.showWhenIdle,
            isHoveringNotch: isHoveringNotch,
            isPreviewing: isPreviewing
        ))
    }

    /// What the Lock Screen shows while the Mac is locked, if anything.
    public var lockScreenContent: LockScreenContent? {
        LockScreenContent.choose(
            timer: settings.timerEnabled && timer.isActive,
            music: homeHasMedia,
            stopwatch: settings.timerEnabled && stopwatch.isActive,
            power: power.snapshot
        )
    }

    /// The music view shows a line of lyrics: the song has timed lyrics, and the view is on it
    /// rather than on another app that's playing.
    public var showsLyrics: Bool {
        settings.nowPlayingEnabled && settings.lyricsEnabled && lyrics.current != nil && nowPlaying.selectedSource == nil
            && !lyricsHidden
    }

    /// The music view shows the lyrics page (several lines) instead of the controls.
    public var showsLyricsPage = false

    /// The playing song's lyrics translated, line by line (nil for lines without words), once
    /// the translation has run for it.
    public var lyricTranslation: (song: String, lines: [String?])?
    /// Worked out once per set of lyrics (keyed by the lyrics, which arrive a moment after the song).
    @ObservationIgnored private var lyricsLanguageCache: (lyrics: SyncedLyrics, code: String?)?
    @ObservationIgnored private var romanizedCache: (lyrics: SyncedLyrics, lines: [String?])?

    /// The playing song's lyrics are in a language other than yours.
    public var lyricsLanguage: String? {
        guard let lyrics = lyrics.current else { return nil }
        if let cached = lyricsLanguageCache, cached.lyrics == lyrics { return cached.code }
        let code = LyricsLanguage.detect(lyrics).flatMap { LyricsLanguage.needsTranslation($0) ? $0 : nil }
        lyricsLanguageCache = (lyrics, code)
        return code
    }

    /// The playing song's lines in Latin letters (nil where a line needs none or can't be done).
    public var romanizedLines: [String?] {
        guard let lyrics = lyrics.current else { return [] }
        if let cached = romanizedCache, cached.lyrics == lyrics { return cached.lines }
        let lines = Romanization.lines(lyrics.lines.map(\.text))
        romanizedCache = (lyrics, lines)
        return lines
    }

    /// Line `index` romanised, when romanisation is on and it has a spelling.
    public func romanizedLine(_ index: Int) -> String? {
        guard settings.romanizeLyrics else { return nil }
        let lines = romanizedLines
        return lines.indices.contains(index) ? lines[index] : nil
    }

    /// The translation of line `index` of the playing song, if it has one.
    public func translatedLine(_ index: Int) -> String? {
        guard settings.translateLyrics, let translation = lyricTranslation, translation.song == lyricsSongKey,
              translation.lines.indices.contains(index) else { return nil }
        return translation.lines[index]
    }

    /// Names the playing song for its saved lyrics offset and hiding.
    var lyricsSongKey: String? {
        guard let info = nowPlaying.info, !info.title.isEmpty else { return nil }
        return "\(info.title)|\(info.artist)".lowercased()
    }

    private var lyricsHidden: Bool { lyricsSongKey.map(settings.hiddenLyrics.contains) ?? false }

    /// Seconds to add to the song's position when finding its line: positive shows lines sooner.
    public var lyricsOffset: Double { lyricsSongKey.flatMap { settings.lyricsOffsets[$0] } ?? 0 }

    /// Lyrics running late or early: moves them for this song, in quarter seconds.
    public func nudgeLyrics(by seconds: Double) {
        guard let key = lyricsSongKey else { return }
        let value = ((lyricsOffset + seconds) * 4).rounded() / 4
        var offsets = settings.lyricsOffsets
        offsets[key] = abs(value) < 0.01 ? nil : min(max(value, -10), 10)
        // A few hundred songs is plenty; drop the oldest-looking entries past that.
        if offsets.count > 300, let drop = offsets.keys.sorted().first(where: { $0 != key }) { offsets[drop] = nil }
        settings.lyricsOffsets = offsets
    }

    /// Copies a picture of the line being sung, with the song and its art, to share. False when
    /// there's no line right now.
    @discardableResult
    public func copyLyricCard() -> Bool {
        let service = nowPlaying
        guard let lyrics = lyrics.current, let info = service.info,
              let elapsed = info.elapsed(at: .now),
              let index = lyrics.index(at: elapsed + LyricsLine.lead + lyricsOffset) else { return false }
        // An instrumental break shares the line before it.
        guard let line = lyrics.lines[...index].last(where: { !$0.text.isEmpty })?.text else { return false }
        let lineIndex = lyrics.lines[...index].lastIndex(where: { !$0.text.isEmpty }) ?? index
        let card = LyricCard(line: romanizedLine(lineIndex) ?? line,
                             title: info.title, artist: info.artist, artwork: service.artwork,
                             accent: NotchColor.accent(service.accent))
        let renderer = ImageRenderer(content: card)
        renderer.scale = 2
        guard let image = renderer.nsImage else { return false }
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.writeObjects([image])
    }

    /// The lyrics are for another song or version: hide them for this one.
    public func hideLyricsForSong() {
        guard let key = lyricsSongKey else { return }
        showsLyricsPage = false
        settings.hiddenLyrics = Array((settings.hiddenLyrics + [key]).suffix(300))
    }

    public var homeHasMedia: Bool {
        settings.nowPlayingEnabled && nowPlaying.info?.hasContent == true
    }

    /// Files can be dropped on the notch when at least one destination is on.
    public var acceptsFileDrops: Bool {
        settings.airDropEnabled || settings.trayEnabled
    }

    /// The calendar row shows the next event, or a button to connect the calendar.
    public var showsCalendarRow: Bool {
        // Always shown when switched on, so there's a way to connect or fix access from Home.
        settings.calendarEnabled
    }

    public var favoriteShortcuts: [String] {
        guard settings.shortcutsEnabled else { return [] }
        return settings.favoriteShortcuts
    }

    public var homeContent: HomeContent {
        HomeContent(
            hasMedia: homeHasMedia,
            hasEvent: showsCalendarRow,
            hasTimer: settings.timerEnabled,
            hasShortcuts: !favoriteShortcuts.isEmpty,
            hasMediaSwitcher: !nowPlaying.otherSources.isEmpty,
            hasLyrics: showsLyrics,
            hasClipboardSearch: isSearchingClipboard,
            hasAnchor: stopwatch.label != nil
        )
    }

    /// The saved shortcuts beside Home whose feature is switched on, in order. One switched off
    /// in Settings is hidden, and comes back when it's switched on again.
    public var featureShortcuts: [LauncherItem] {
        let available = launcherItems
        return settings.featureShortcuts.filter(available.contains)
    }

    /// Adds a shortcut. When every slot is taken but some belong to switched-off features, the
    /// hidden one makes room, since the user can only see and count the visible ones.
    @discardableResult
    public func addFeatureShortcut(_ item: LauncherItem) -> Bool {
        guard featureShortcuts.count < SettingsStore.maximumFeatureShortcuts else { return false }
        var saved = settings.featureShortcuts
        if saved.count >= SettingsStore.maximumFeatureShortcuts, let hidden = saved.lastIndex(where: { !launcherItems.contains($0) }) {
            saved.remove(at: hidden)
            settings.featureShortcuts = saved
        }
        return settings.addFeatureShortcut(item)
    }

    /// Opens Home on the very first launch, so a new user sees the app start, and closes it
    /// again after a few seconds unless they've moved onto it.
    public func showHomeBriefly(for seconds: Double = 6) {
        showTab(.home)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.expandTarget == .home, !self.pointerEnteredExpanded, !self.isHoveringPill else { return }
            self.collapse()
        }
    }

    /// Tiles in the launcher grid: everything that's switched on.
    public var launcherItems: [LauncherItem] {
        LauncherItem.allCases.filter { item in
            switch item {
            case .nowPlaying: settings.nowPlayingEnabled
            case .timer, .stopwatch: settings.timerEnabled
            case .calendar: settings.calendarEnabled
            case .reminders: settings.remindersEnabled
            case .clipboard: settings.clipboardEnabled
            case .files: settings.trayEnabled
            case .scratchpad: settings.notesEnabled
            case .mirror: settings.mirrorEnabled
            case .keepAwake, .stats, .weather, .colors, .countdowns, .arcade, .prompter, .studio, .voiceMemo, .cleaning, .ask, .grab, .arrange, .inbox: true
            case .captions: LiveCaptions.isSupported
            case .visualizer: settings.nowPlayingEnabled
            case .appVolume: AppVolumeService.isSupported
            case .aiUsage: settings.aiUsageEnabled
            }
        }
    }

    /// Whether a tile's thing is on right now (music playing, a timer running, kept awake).
    public func isLive(_ item: LauncherItem) -> Bool {
        switch item {
        case .nowPlaying: nowPlaying.info?.isPlaying == true
        case .timer: timer.isActive
        case .stopwatch: stopwatch.isActive
        case .keepAwake: keepAwake.isOn
        case .stats: settings.statsEnabled
        case .aiUsage: settings.aiUsageLive
        case .voiceMemo: memo.isRecording
        case .captions: captions.isOn
        case .inbox: inbox.unread > 0
        default: false
        }
    }

    /// A peeko:// link was opened.
    public func handle(_ link: PeekoLink) {
        switch link {
        // A link never replaces a timer that's already running.
        case .timer(let minutes): if !timer.isActive { startTimer(TimeInterval(minutes * 60)) }
        case .focus(let minutes): if !timer.isActive { startSession(.focus, minutes: minutes) }
        case .done(let title, let succeeded): receive(.shortcut(name: title, succeeded: succeeded))
        case .open(let item): open(item)
        }
    }

    /// A tile was clicked or its shortcut pressed.
    public func open(_ item: LauncherItem) {
        switch item {
        case .nowPlaying:
            if activeActivities.contains(.nowPlaying) { expand(.activity(.nowPlaying)) } else { showTab(.home) }
        case .timer:
            if timer.isActive {
                expand(.activity(.timer))
            } else {
                timerPanelMode = .timer
                showTab(.timers)
            }
        case .stopwatch:
            if stopwatch.isActive {
                expand(.activity(.stopwatch))
            } else {
                timerPanelMode = .stopwatch
                showTab(.timers)
            }
        case .calendar: showTab(.calendar)
        case .reminders: showTab(.reminders)
        case .clipboard: showTab(.clipboard)
        case .files: showTab(.tray)
        case .scratchpad: showTab(.notes)
        case .mirror: showTab(.mirror)
        case .keepAwake:
            keepAwake.toggle()
            Haptics.perform(enabled: settings.hapticsEnabled)
        case .stats:
            // Its own panel, like Files. The panel has the switch for memory and CPU beside the camera.
            showTab(.stats)
        case .weather:
            // Opening Weather is asking for it: switch it on, and the view asks for a city if needed.
            if !settings.weatherEnabled { settings.weatherEnabled = true }
            showTab(.weather)
        case .colors: showTab(.colors)
        case .countdowns: showTab(.countdowns)
        case .arcade: showTab(.arcade)
        case .prompter: showTab(.prompter)
        case .studio: showTab(.studio)
        case .visualizer: showTab(.visualizer)
        case .voiceMemo: toggleVoiceMemo()
        case .cleaning: cleanKeyboard()
        case .ask: showTab(.ask)
        case .captions: showTab(.captions)
        case .inbox: showTab(.inbox)
        case .arrange: showTab(.arrange)
        case .grab: grabScreen()
        case .appVolume: if AppVolumeService.isSupported { showTab(.appVolume) }
        case .aiUsage:
            // A switch like Stats: the limit left beside the camera, and the checks behind it.
            settings.aiUsageInNotch.toggle()
            syncAIUsageRefreshes()
            Haptics.perform(enabled: settings.hapticsEnabled)
        }
    }

    public var layout: IslandLayout {
        engine.layout(for: presentation, home: homeContent, hovering: isHoveringPill)
    }

    // MARK: Pointer

    /// Pip's eyes follow the pointer anywhere on screen: a few glances a second while it moves,
    /// none while it rests.
    public func notePointerMoved() {
        guard settings.appearance.companion, Date.now.timeIntervalSince(lastPointerGlance) > 0.25 else { return }
        lastPointerGlance = .now
        pointerGlance &+= 1
    }

    /// Updates hover state for a pointer position in window coordinates. Returns whether the
    /// window should receive mouse events there.
    @discardableResult
    public func pointerMoved(to point: CGPoint?) -> Bool {
        let current = presentation
        let engine = engine
        let inside: Bool
        var onBubble = false
        if current.isHidden {
            // The usual state: no layout to work out, just the notch's spot.
            inside = point.map(engine.notchHoverRect.contains) ?? false
        } else {
            let resting = engine.layout(for: current, home: homeContent, hovering: false)
            inside = point.map { point in
                engine.interactiveRects(for: current, layout: resting).contains { $0.contains(point) }
            } ?? false
            if inside, let point, case .compact(_, .some) = current {
                onBubble = engine.bubbleHitRect(resting).contains(point)
            }
        }

        // A display without a notch has nothing to see until the pointer rests on the notch's
        // spot for the hover delay. Until then the menu bar underneath keeps its clicks.
        let waitsForReveal = current.isHidden && engine.isVirtualNotch
        if case .hidden = current {
            if waitsForReveal {
                setHovering(pill: false, notch: inside && isHoveringNotch)
                if inside, !isHoveringNotch { scheduleReveal() } else if !inside { cancelReveal() }
            } else {
                setHovering(pill: false, notch: inside)
            }
        } else {
            cancelReveal()
            setHovering(pill: inside, notch: false)
        }

        if current.isExpandedFamily {
            if inside {
                pointerEnteredExpanded = true
                collapseTask?.cancel()
                collapseTask = nil
            } else if pointerEnteredExpanded, settings.collapseOnPointerExit, expandTarget != nil, expandTarget != .notes {
                scheduleCollapse()
            }
        }

        if settings.notchOpenMode == .hover, inside, case .compact(let primary, let secondary) = current {
            // Like any activity, hovering Stats opens Stats; hovering the bubble opens its own.
            scheduleHoverExpand(.activity(onBubble ? secondary ?? primary : primary))
        } else if settings.notchOpenMode == .hover, inside, current == .idle || (current.isHidden && (!waitsForReveal || isHoveringNotch)) {
            // The tucked-away notch, or the resting pill (Show when idle, or while previewing a
            // size in Settings), opens Home.
            scheduleHoverExpand(.home)
        } else if !inside {
            cancelHoverExpand()
        }

        let takesMouse = inside && (!waitsForReveal || isHoveringNotch)
        return takesMouse || isFileDragNear
    }

    /// The pointer is on the spot of a hidden notch and it's about to appear.
    public var isRevealPending: Bool { revealTask != nil }

    private func scheduleReveal() {
        guard revealTask == nil else { return }
        revealTask = Task { [weak self] in
            let ms = Int(((self?.settings.hoverDelay ?? 0.4) * 1000).rounded())
            try? await Task.sleep(for: .milliseconds(max(50, ms)))
            guard !Task.isCancelled, let self else { return }
            self.revealTask = nil
            guard self.presentation.isHidden else { return }
            self.setHovering(pill: false, notch: true)
            // With Hover, it then opens after the same delay, like the MacBook's notch does.
            if self.settings.notchOpenMode == .hover {
                self.scheduleHoverExpand(.home)
            }
        }
    }

    private func cancelReveal() {
        revealTask?.cancel()
        revealTask = nil
    }

    private func setHovering(pill: Bool, notch: Bool) {
        if isHoveringPill != pill { isHoveringPill = pill }
        if isHoveringNotch != notch { isHoveringNotch = notch }
        syncEscape()
    }

    /// Escape closes the open notch while the pointer is on it. Not in Notes or Clipboard's
    /// search, where Escape belongs to the text field.
    var wantsEscape: Bool {
        expandTarget != nil && isHoveringPill && expandTarget != .notes && !isSearchingClipboard
            && !(expandTarget == .nook(.weather) && weatherNeedsCity) && !isAddingCountdown && expandTarget != .nook(.ask)
            && !(expandTarget == .tray && toolbox?.needsKeyboard == true)
    }

    /// The system magnifier picks a colour anywhere on screen; it's kept and its hex copied.
    public func pickColor() {
        colorSampler.show { [weak self] color in
            guard let rgb = color?.usingColorSpace(.sRGB) else { return }
            let picked = PickedColor(red: Double(rgb.redComponent), green: Double(rgb.greenComponent), blue: Double(rgb.blueComponent))
            Task { @MainActor in self?.keep(picked) }
        }
    }

    func keep(_ color: PickedColor) {
        picks.add(color)
        copy(color.hex)
        Haptics.perform(enabled: settings.hapticsEnabled)
    }

    public func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// The Weather view is asking where (a city, or your location), so it takes the keyboard.
    public var weatherNeedsCity: Bool {
        let noCity = settings.weatherCity.trimmingCharacters(in: .whitespaces).isEmpty
        return (noCity && !settings.weatherUsesLocation) || weather.status == .unknownCity || weather.status == .locationDenied
    }

    /// Sets the Weather city from the notch and starts fetching.
    public func setWeatherCity(_ city: String) {
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        settings.weatherEnabled = true
        settings.weatherUsesLocation = false
        settings.weatherCity = trimmed
        syncWeather()
    }

    /// Weather follows the Mac's location. macOS asks for permission the first time.
    public func useWeatherLocation() {
        settings.weatherEnabled = true
        settings.weatherUsesLocation = true
        syncWeather()
    }

    /// Back to asking where: the Weather view shows its city and location choice again.
    public func changeWeatherPlace() {
        settings.weatherUsesLocation = false
        settings.weatherCity = ""
        syncWeather()
    }

    /// At or below freezing where you are.
    var isFreezing: Bool {
        guard settings.weatherEnabled, let now = weather.current else { return false }
        return now.temperature <= (Locale.current.measurementSystem == .us ? 32 : 0)
    }

    private func syncWeather() {
        weather.update(enabled: settings.weatherEnabled, city: settings.weatherCity, useLocation: settings.weatherUsesLocation)
    }

    private func syncEscape() {
        if hotKeys.holdsEscape != wantsEscape { hotKeys.setEscape(wantsEscape) }
    }

    /// A click anywhere outside the pill.
    public func outsideClick() {
        if expandTarget != nil {
            collapse()
        }
    }

    // MARK: Taps and gestures

    public func tapPill() {
        switch presentation {
        case .hidden, .idle:
            expand(.home)
        case .compact(let primary, _):
            expand(.activity(primary))
        case .alert(.download(let url)):
            NSWorkspace.shared.activateFileViewerSelecting([url])
            dismissAlert()
        case .alert(.pickUp(let spot)):
            PickUpService.resume(spot)
            dismissAlert()
        case .alert(.hiddenApp(_, let id)):
            focusGuard.allow(id)
            dismissAlert()
        case .alert(.cleaning):
            // Wiping the trackpad clicks too; only the Unlock button ends it early.
            break
        // Alerts lead somewhere: the meeting, or the power details behind a battery alert.
        case .alert(.upcomingEvent(_, _, let join)):
            dismissAlert()
            if let join { NSWorkspace.shared.open(join) } else { expand(.nook(.calendar)) }
        case .alert(.lowBattery):
            // Low on battery: see what's draining it.
            UserDefaults.standard.set("power", forKey: "stats.topBy")  // the card's @AppStorage
            dismissAlert()
            expand(.nook(.stats))
        case .alert(.charging):
            dismissAlert()
            expand(.nook(.stats))
        case .alert(.agentRequest):
            // Needs an answer from its buttons; a stray click mustn't count as one.
            break
        case .alert(.updateAvailable):
            dismissAlert()
            onOpenSoftwareUpdate?()
        case .alert(let alert) where alert != .timerFinished:
            dismissAlert()
        default:
            break
        }
    }

    public func tapBubble() {
        if case .compact(_, let secondary?) = presentation {
            expand(.activity(secondary))
        }
    }

    public func expand(_ target: ExpandTarget) {
        // Stats and AI usage open as panels in the nook, with the grid and Home a click away.
        let target: ExpandTarget = switch target {
        case .activity(.stats): .nook(.stats)
        case .activity(.aiUsage): .nook(.aiUsage)
        case .activity(.captions): .nook(.captions)
        case .activity(.card): .nook(.inbox)
        default: target
        }
        cancelReveal()
        cancelHoverExpand()
        collapseTask?.cancel()
        collapseTask = nil
        pointerEnteredExpanded = isHoveringPill
        if expandTarget != target {
            expandTarget = target
            Haptics.perform(enabled: settings.hapticsEnabled)
        }
    }

    public func collapse() {
        collapseTask?.cancel()
        collapseTask = nil
        pointerEnteredExpanded = false
        guard expandTarget != nil else { return }
        isTypingInNook = false
        isSearchingClipboard = false
        isEditingShortcuts = false
        if expandTarget == .notes { notes.save() }
        // A half-typed password isn't kept for the next person to open the notch.
        if let toolbox, toolbox.tool?.fields(for: toolbox.urls).contains(where: \.isSecret) == true { self.toolbox = nil }
        expandTarget = nil
        syncStatsSampling()
        if !setAsideAgentRequests.isEmpty {
            // Back to the requests that were set aside to use Home.
            setAsideAgentRequests.removeAll()
            syncAgentAlert()
        } else {
            pumpAlerts()
        }
    }

    /// Two-finger swipe: bring the next activity to the front.
    public func cyclePrimary(forward: Bool) {
        let active = activeActivities
        let current = PresentationResolver.ordered(active, preferred: preferredPrimary).first
        guard let next = PresentationResolver.nextPrimary(active, current: current, forward: forward) else { return }
        preferredPrimary = next
        Haptics.perform(enabled: settings.hapticsEnabled)
    }

    private func scheduleCollapse() {
        guard collapseTask == nil else { return }
        collapseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled, let self else { return }
            self.collapseTask = nil
            // What you're typing isn't lost because the pointer drifted off.
            let isTyping = self.isTypingInNook || self.isAddingCountdown || (self.expandTarget == .nook(.ask) && !self.ask.query.isEmpty)
            if !self.isHoveringPill, !isTyping {
                self.collapse()
            }
        }
    }

    private func cancelHoverExpand() {
        hoverExpandTask?.cancel()
        hoverExpandTask = nil
        hoverExpandTarget = nil
    }

    private func scheduleHoverExpand(_ target: ExpandTarget) {
        if hoverExpandTask != nil {
            guard hoverExpandTarget != target else { return }
            cancelHoverExpand()
        }
        hoverExpandTarget = target
        hoverExpandTask = Task { [weak self] in
            let ms = Int(((self?.settings.hoverDelay ?? 0.2) * 1000).rounded())
            try? await Task.sleep(for: .milliseconds(max(50, ms)))
            guard !Task.isCancelled, let self else { return }
            self.hoverExpandTask = nil
            self.hoverExpandTarget = nil
            switch (target, self.presentation) {
            case (.activity(let kind), .compact(let primary, let secondary)) where self.isHoveringPill && (primary == kind || secondary == kind):
                self.expand(target)
            case (.home, .hidden) where self.isHoveringNotch, (.home, .idle) where self.isHoveringPill:
                self.expand(.home)
                self.pointerEnteredExpanded = true
            default:
                break
            }
        }
    }

    // MARK: Alerts

    public func receive(_ alert: IslandAlert) {
        guard isEnabled(alert) else { return }
        if let reaction = Self.pipReaction(to: alert) {
            // Smile after the alert, not underneath it.
            pipReaction = reaction
            pipCelebratedAt = Date().addingTimeInterval(min(alert.displayDuration, 20))
        }
        if alerts.enqueue(alert, now: Date()) {
            scheduleAlertExpiry()
        }
        pumpAlerts()
    }

    /// You came back (or it's morning): Pip smiles once on waking.
    public func pipWokeUp() {
        pipReaction = .happy
        pipCelebratedAt = Date()
    }

    /// The face Pip makes after an alert, if it makes one.
    nonisolated static func pipReaction(to alert: IslandAlert) -> Pip.Mood? {
        switch alert {
        case .charging(_, let isCharging) where isCharging && !isCelebration(alert): .perky
        case .shortcut(_, succeeded: false), .network(online: false): .sorry
        case .network(online: true): .happy
        case .upcomingEvent: .expectant
        case .headphones: .tunedIn
        case .restEyes: .refreshed
        default: isCelebration(alert) ? .happy : nil
        }
    }

    /// Finishing things Pip is pleased about.
    nonisolated static func isCelebration(_ alert: IslandAlert) -> Bool {
        switch alert {
        case .agentFinished, .download, .welcome: true
        case .shortcut(_, let succeeded): succeeded
        case .charging(let level, let isCharging): isCharging && level >= 100
        default: false
        }
    }

    public func dismissAlert() {
        if alerts.current == .timerFinished {
            stopTimerAlarm()
            return
        }
        if case .agentRequest(let request) = alerts.current {
            // Closing it sends the question back to the assistant's own window.
            agents.answer(request.id, .ask)
            return
        }
        keyboardLock.unlock()
        // Closed early: Pip's face is due now, not when the alert would have ended.
        if let due = pipCelebratedAt, due > .now { pipCelebratedAt = .now }
        alerts.dismissCurrent()
        pumpAlerts()
        scheduleAlertExpiry()
    }

    private func isEnabled(_ alert: IslandAlert) -> Bool {
        switch alert {
        case .charging: settings.chargingAlertsEnabled
        case .lowBattery: settings.lowBatteryAlertsEnabled
        case .headphones: settings.headphoneAlertsEnabled
        case .level: settings.levelsEnabled
        case .upcomingEvent: settings.calendarEnabled
        case .download: settings.downloadsEnabled
        case .updateAvailable: true
        case .timerFinished, .welcome, .shortcut: true
        // The bridge's list follows the settings.
        case .agentRequest(let request): agents.enabledKinds.contains(request.kind)
        case .agentFinished: settings.agentFinishedAlerts
        case .pickUp: settings.pickUpEnabled
        case .network: settings.networkAlertsEnabled
        case .restEyes, .hiddenApp, .cleaning: true
        }
    }

    /// Requests set aside to use Home. They keep waiting (and can still be answered in the
    /// assistant's window) and come back when the notch closes.
    private var setAsideAgentRequests: Set<UUID> = []

    /// Leaves the request on show unanswered and opens Home.
    public func setAsideAgentRequest() {
        guard case .agentRequest(let request) = alerts.current else { return }
        setAsideAgentRequests.insert(request.id)
        alerts.dismissCurrent()
        scheduleAlertExpiry()
        expand(.home)
    }

    /// Answers the request on show.
    public func answerAgent(_ decision: AgentDecision) {
        guard case .agentRequest(let request) = alerts.current else { return }
        agents.answer(request.id, decision)
    }

    /// Keeps the notch showing the oldest waiting request, one at a time.
    private func syncAgentAlert() {
        setAsideAgentRequests.formIntersection(agents.pending.map(\.id))
        let head = agents.pending.first { !setAsideAgentRequests.contains($0.id) }
        if case .agentRequest(let shown) = alerts.current, shown.id != head?.id {
            alerts.dismissCurrent()
            scheduleAlertExpiry()
        }
        if let head, alerts.current != .agentRequest(head), !alerts.pending.contains(.agentRequest(head)) {
            alerts.removeAll(of: .agent)
            receive(.agentRequest(head))
        } else {
            pumpAlerts()
        }
    }

    private func pumpAlerts() {
        if alerts.promote(now: Date(), allowNonUrgent: expandTarget == nil) {
            scheduleAlertExpiry()
        }
    }

    private func scheduleAlertExpiry() {
        alertTask?.cancel()
        alertTask = nil
        guard let expiry = alerts.expiry else { return }
        let delay = max(0, expiry.timeIntervalSinceNow)
        alertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            // Someone's reading it: an alert never vanishes from under the pointer. Volume and
            // brightness feedback still goes as soon as it's stale, and the keyboard always comes back.
            if self.isHoveringPill, let alert = self.alerts.current, !alert.isInstant, alert.kind != .cleaning {
                self.alertTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    self?.alertTask = nil
                    self?.scheduleAlertExpiry()
                }
                return
            }
            let wasTimer = self.alerts.current == .timerFinished
            let agentRequest: AgentRequest? = if case .agentRequest(let request) = self.alerts.current { request } else { nil }
            let removed = self.alerts.expire(now: Date())
            if removed { self.keyboardLock.unlock() }
            self.alertTask = nil
            if removed {
                if let agentRequest { self.agents.answer(agentRequest.id, .ask) }
                if wasTimer {
                    // Nobody stopped it: clear the finished timer along with its alert.
                    self.alarm.stop()
                    self.timer.cancel()
                }
                self.pumpAlerts()
            }
            // Covers a wake-up before the deadline (for example after a clock change).
            if self.alertTask == nil {
                self.scheduleAlertExpiry()
            }
        }
    }

    // MARK: Timer

    public func startTimer(_ duration: TimeInterval) {
        stopAlarmIfNeeded()
        timer.start(duration: duration)
        collapse()
    }

    /// Starts a focus session, or the break after one. Lengths come from Settings unless given.
    public func startSession(_ mode: TimerMode, minutes chosen: Int? = nil) {
        let minutes = chosen ?? {
            switch mode {
            case .focus: settings.focusMinutes
            case .rest: settings.breakMinutes
            case .plain: 0
            }
        }()
        guard minutes > 0 else { return }
        alarm.stop()
        alerts.removeAll(of: .timer)
        timer.start(duration: TimeInterval(minutes * 60), mode: mode)
        if mode == .focus { focusGuard.sessionStarted() }
        collapse()
        pumpAlerts()
        scheduleAlertExpiry()
    }

    public func cancelTimer() {
        timer.cancel()
    }

    /// "Start" in the Timer panel.
    public func startFromPanel() {
        switch timerPanelMode {
        case .timer: startTimer(TimeInterval(timerPanelMinutes * 60))
        case .focus: startSession(.focus, minutes: focusPanelMinutes)
        case .stopwatch:
            stopwatch.begin(label: anchorDraft)
            anchorDraft = ""
            isTypingInNook = false
            collapse()
        }
    }

    public func resetStopwatch() {
        stopwatch.reset()
    }

    // MARK: Gestures

    /// Two fingers pulled down on the notch open it; pushed up close it.
    public func pull(open: Bool) {
        if open {
            switch presentation {
            case .hidden, .idle: expand(.home)
            case .compact(let primary, _): expand(.activity(primary))
            default: break
            }
        } else if expandTarget != nil {
            collapse()
        }
    }

    /// A sideways swipe skips songs when music is in front, and otherwise swaps activities.
    public func swipe(forward: Bool) {
        let front: ActivityKind? = switch presentation {
        case .compact(let primary, _): primary
        case .expanded(let kind): kind
        default: nil
        }
        if front == .nowPlaying {
            if forward { nowPlaying.nextTrack() } else { nowPlaying.previousTrack() }
            Haptics.perform(enabled: settings.hapticsEnabled)
        } else if case .compact = presentation {
            cyclePrimary(forward: forward)
        }
    }

    private func timerDidFinish() {
        if let finished = timer.timer, finished.mode == .focus {
            settings.focusLog.add(minutes: Int((finished.duration / 60).rounded()), on: .now)
        }
        receive(.timerFinished)
        if settings.timerSound {
            alarm.start()
        }
    }

    /// "Stop" on the timer-done alert.
    public func stopTimerAlarm() {
        // Now, not when it rang: the alert was covering Pip until you got here.
        pipReaction = timer.timer?.mode == .rest ? .refreshed : .surprised
        pipCelebratedAt = Date()
        alarm.stop()
        timer.cancel()
        alerts.removeAll(of: .timer)
        pumpAlerts()
        scheduleAlertExpiry()
    }

    /// "Repeat" on the timer-done alert.
    public func repeatTimer() {
        alarm.stop()
        alerts.removeAll(of: .timer)
        timer.repeatLast()
        pumpAlerts()
        scheduleAlertExpiry()
    }

    private func stopAlarmIfNeeded() {
        if alerts.current == .timerFinished || alerts.pending.contains(.timerFinished) {
            alarm.stop()
            alerts.removeAll(of: .timer)
            pumpAlerts()
        }
    }

    // MARK: AirDrop

    public func fileDragChanged(isDragging: Bool, at point: CGPoint?) {
        if !isDragging {
            isDraggingFromTray = false
        }
        let dragging = acceptsFileDrops && isDragging && !isDraggingFromTray && !isDocumentWindowDrag
        if dragging != isDraggingFile { isDraggingFile = dragging }
        let near = acceptsFileDrops && isDragging && !isDraggingFromTray
            && (point.map { engine.dropZone.contains($0) } ?? false)
        if near != isFileDragNear {
            isFileDragNear = near
        }
        if !isDragging, isDropTargeted {
            setTargeted(nil, false)
        }
    }

    /// Called by each half of the drop target as files move over it.
    public func setTargeted(_ zone: DropZone?, _ targeted: Bool) {
        if targeted {
            targetedZone = zone
        } else if zone == nil || targetedZone == zone {
            targetedZone = nil
        }
        let any = targetedZone != nil
        if isDropTargeted != any { isDropTargeted = any }
    }

    @discardableResult
    public func acceptDrop(_ urls: [URL], into destination: DropZone) -> Bool {
        let supported = urls.filter(DropPolicy.isSupported)
        guard !supported.isEmpty else { return false }
        switch destination {
        case .tray: return settings.trayEnabled && addToTray(supported) > 0
        case .airDrop: return settings.airDropEnabled && airDrop(supported.filter(\.isFileURL))
        }
    }

    public func showDropFailure(_ message: String) {
        tray.reportFailure(message)
        expand(.tray)
        pointerEnteredExpanded = true
    }

    /// Keeps dropped files in the tray and shows them.
    @discardableResult
    public func addToTray(_ urls: [URL]) -> Int {
        isFileDragNear = false
        setTargeted(nil, false)
        toolbox = nil
        let added = tray.add(urls)
        expand(.tray)
        pointerEnteredExpanded = true
        if added > 0 {
            Haptics.perform(enabled: settings.hapticsEnabled)
        } else {
            NSSound.beep()
        }
        return added
    }

    /// Which way the last page change went along the strip: 1 right, -1 left, 0 neither.
    /// The page slides in from that side, so the strip reads as a row of places.
    public private(set) var tabStep = 0

    /// A page's place along the strip: Home, then the shortcuts beside it, then anything else,
    /// then the grid (its button is on the far right).
    func stripPosition(_ tab: HomeTab) -> Int {
        if tab == .home { return 0 }
        if tab == .launcher { return featureShortcuts.count + 2 }
        let item = LauncherItem.forTab(tab, stopwatch: timerPanelMode == .stopwatch)
        return item.flatMap { featureShortcuts.firstIndex(of: $0) }.map { $0 + 1 } ?? featureShortcuts.count + 1
    }

    /// A sideways swipe on an open page moves to the next one along the strip, as on iPhone's
    /// Home Screen. Keep Awake is a switch, not a page, so it's passed over.
    public func swipeTab(forward: Bool) {
        guard let tab = presentation.homeTab else { return }
        let pages: [LauncherItem?] = [nil] + featureShortcuts
        let here = stripPosition(tab)
        let stops = pages.indices.filter { ![.keepAwake, .grab].contains(pages[$0]) }
        guard let next = forward ? stops.first(where: { $0 > here }) : stops.last(where: { $0 < here }) else { return }
        Haptics.perform(enabled: settings.hapticsEnabled)
        if let item = pages[next] { open(item) } else { showTab(.home) }
    }

    public func showTab(_ tab: HomeTab) {
        if let current = presentation.homeTab {
            tabStep = (stripPosition(tab) - stripPosition(current)).signum()
        }
        if tab == .home || tab == .calendar { calendar.refreshAccess() }
        if tab == .reminders { reminders.refreshAccess() }
        if tab == .tray { tray.pruneMissing() }
        if tab == .mirror { camera.refresh() }
        if tab == .weather { weather.refreshIfStale() }
        if tab == .ask { ask.loadApps() }
        if tab == .inbox, settings.inboxEnabled { inbox.start() }
        // Editing belongs to the grid; going anywhere else ends it, and so does reopening the grid.
        isEditingShortcuts = false
        expand(ExpandTarget(tab))
    }

    /// Sends dropped files with AirDrop. Returns false if AirDrop can't take them.
    @discardableResult
    public func airDrop(_ urls: [URL]) -> Bool {
        isFileDragNear = false
        setTargeted(nil, false)
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
            log.notice("AirDrop is not available for the dropped items")
            NSSound.beep()
            return false
        }
        Haptics.perform(enabled: settings.hapticsEnabled)
        NSApp.activate()
        service.perform(withItems: urls)
        return true
    }

    // MARK: Observation

    /// Clears choices that point at activities which have ended, so they don't come back
    /// expanded the next time the activity starts.
    private func observeActivities() {
        withObservationTracking {
            _ = activeActivities
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.reconcile()
                self.observeActivities()
            }
        }
    }

    /// AI usage is checked only while it's on in Settings and its tile is switched on.
    private func syncAIUsageRefreshes() {
        if settings.aiUsageLive { aiUsage.startAutomaticRefreshes() } else { aiUsage.stopAutomaticRefreshes() }
    }

    /// Stats reads the system only while it's showing; music, a timer or another open view
    /// pushes it aside, and then there's nothing to update. Disk and network are read only while the panel (or the
    /// elongated Home's Stats widget) is open, since the notch shows just memory and CPU.
    private func syncStatsSampling() {
        let panelOpen = expandTarget == .nook(.stats)
        guard settings.statsEnabled || panelOpen else {
            stats.stop()
            return
        }
        let detailed = panelOpen || (expandTarget == .home && settings.appearance.nookLayout == .elongated && settings.statsEnabled)
        stats.detailed = detailed
        // Behind an open view the readout isn't showing, so there's nothing to update. Home
        // shows it in its live section.
        if detailed || (activeActivities.contains(.stats) && (expandTarget == nil || expandTarget == .home)) {
            stats.start()
        } else {
            stats.pause()
        }
    }

    private func reconcile() {
        syncStatsSampling()
        let active = activeActivities
        if case .activity(let kind) = expandTarget, !active.contains(kind) {
            collapse()
        }
        if let preferredPrimary, !active.contains(preferredPrimary) {
            self.preferredPrimary = nil
        }
    }

    /// Plays the chosen noise while a Pomodoro runs, and stops it when it pauses or ends.
    private func observeFocusSound() {
        var running = false
        if let current = timer.timer, current.mode == .focus, case .running = current.phase { running = true }
        focusSound.play(running ? settings.focusSound : .off)
        withObservationTracking {
            _ = timer.timer
            _ = settings.focusSound
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeFocusSound() }
        }
    }

    /// A picture of this week's focus, with the badges earned, on the clipboard: ready to post.
    public func copyFocusCard() -> Bool {
        let log = settings.focusLog
        let renderer = ImageRenderer(content: FocusCard(week: log.week(ending: .now), streak: log.streak(on: .now),
                                                        badges: FocusBadge.earned(log, on: .now)))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return false }
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.writeObjects([image])
    }

    /// Pick up where you left off: on while it's switched on, and calls count as a break.
    private func observePickUp() {
        if settings.pickUpEnabled { pickUp.start() } else { pickUp.stop() }
        pickUp.intent = { [weak self] in self?.stopwatch.label }
        // Real calls only: dictating or recording a memo also uses the microphone.
        let call = calls.session.flatMap { $0.isCall ? $0 : nil }
        if (call != nil) != pickUpSawCall {
            pickUpSawCall = call != nil
            pickUp.callChanged(active: pickUpSawCall, app: call?.bundleIdentifier)
        }
        withObservationTracking {
            _ = settings.pickUpEnabled
            _ = calls.session
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observePickUp() }
        }
    }

    /// Tells ListenBrainz about each song, when it's connected.
    private func observeScrobbles() {
        listenBrainz.update(settings.nowPlayingEnabled ? nowPlaying.info : nil)
        withObservationTracking {
            _ = nowPlaying.info
            _ = listenBrainz.username
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeScrobbles() }
        }
    }

    /// Looks up lyrics whenever the song changes (or lyrics are switched on or off).
    private func observeLyrics() {
        let info = nowPlaying.info
        let song = info.map { "\($0.title)|\($0.artist)" }
        if song != heardSong {
            heardSong = song
            songChanged()
        }
        lyrics.update(for: info, enabled: settings.nowPlayingEnabled && settings.lyricsEnabled, spotify: settings.spotifyLyrics, netease: settings.neteaseLyrics)
        withObservationTracking {
            _ = nowPlaying.info?.bundleIdentifier
            _ = settings.spotifyLyrics
            _ = settings.neteaseLyrics
            _ = nowPlaying.info?.title
            _ = nowPlaying.info?.artist
            _ = nowPlaying.info?.album
            _ = nowPlaying.info?.duration
            _ = settings.nowPlayingEnabled
            _ = settings.lyricsEnabled
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeLyrics() }
        }
    }

    /// Keeps each hook pointing at this copy of the app (for example after it moved), with the
    /// finished hook only while "Done" alerts are on.
    private func refreshAgentHooks() {
        for kind in settings.agentApprovals {
            guard let command = AgentHookSettings.currentCommand(socket: agents.socketPath, kind: kind),
                  !AgentHookSettings.isCurrent(kind, command: command, finished: settings.agentFinishedAlerts) else { continue }
            try? AgentHookSettings.install(kind, command: command, finished: settings.agentFinishedAlerts)
        }
    }

    private func observeMusicBars() {
        syncMusicBars()
        withObservationTracking {
            _ = nowPlaying.info?.isPlaying
            _ = settings.nowPlayingEnabled
            _ = settings.liveMusicBars
            _ = audioOutput.currentDevice?.id
            _ = isHiddenForFullScreen
            _ = displaysAsleep
            _ = presentation.showsMusic
            _ = listensForPage
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeMusicBars() }
        }
    }

    /// Listens to the Mac's sound only while Live music bars is on, something is playing and the
    /// bars are on screen (music in front, not a timer or Home; not tucked away for a full-screen
    /// film; not with the display asleep).
    private func syncMusicBars() {
        let audible = settings.nowPlayingEnabled && settings.liveMusicBars && nowPlaying.info?.isPlaying == true
            && !isHiddenForFullScreen && !displaysAsleep
        let listens = audible && (presentation.showsMusic || listensForPage)
        if listens, audioTap.isRunning, audioTap.outputDevice != AudioHW.defaultOutputDevice() {
            // Switched to AirPods or speakers: listen through the new output.
            audioTap.stop()
        }
        if listens {
            barsStopTask?.cancel()
            barsStopTask = nil
            if !audioTap.isRunning, barsRestTask == nil, !audioTap.start() { spectrum.reset() }
        } else if !audible {
            if audioTap.isRunning || barsRestTask != nil { stopMusicBars() }
        } else if audioTap.isRunning, barsStopTask == nil {
            // Behind a timer or Home: give it a moment, since those often close again at once.
            barsStopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self else { return }
                self.barsStopTask = nil
                if !self.presentation.showsMusic, !self.listensForPage { self.stopMusicBars() }
            }
        }
    }

    /// "Playing" but silent: macOS access was refused, or the player is muted. Listening keeps the
    /// sound system, and so the Mac, awake, so it stops and tries again now and then.
    private func restMusicBars() {
        stopMusicBars()
        barsSilence.isRetry = true
        barsRestTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(30), tolerance: .seconds(5))
            guard !Task.isCancelled, let self else { return }
            self.barsRestTask = nil
            self.syncMusicBars()
        }
    }

    private func stopMusicBars() {
        barsRestTask?.cancel()
        barsRestTask = nil
        barsSilence = SilenceWatch()
        barsStopTask?.cancel()
        barsStopTask = nil
        audioTap.stop()
        spectrum.reset()
        wideSpectrum.reset()
        beats.reset()
        songBPM = nil
    }

    /// The Visualizer page, and the studio while it jams along, need the music heard.
    var listensForPage: Bool {
        presentation == .nook(.visualizer) || (presentation == .nook(.studio) && jamAlong)
    }

    /// One measurement of what's playing: bars, the Visualizer, beats, tempo and key.
    func hear(_ frame: SystemAudioTap.Frame, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if barsSilence.isTooLong(silent: frame.bars.allSatisfy { $0 < 0.02 }, at: time) { return restMusicBars() }
        spectrum.update(levels: frame.bars)
        // The Visualizer's bands, only while its page is open.
        if presentation == .nook(.visualizer) { wideSpectrum.update(levels: frame.wide) }
        guard spectrum.isCapturing else { return }
        if beats.feed(frame.bars, at: time) {
            beatCount &+= 1
            if songBPM != beats.bpm { songBPM = beats.bpm }
        }
        keyGuess.feed(frame.chroma)
        // A key builds up over seconds; working it out twice a second is plenty.
        framesHeard &+= 1
        guard framesHeard % 15 == 0 else { return }
        let guess = keyGuess.estimate
        if guess?.key != songKey?.key { songKey = guess }
        if jamAlong, let key = guess?.key, studio.settings.scaleLock != key { studio.settings.scaleLock = key }
    }

    /// A new song starts the key guess over.
    func songChanged() {
        keyGuess.reset()
        songKey = nil
        beats.reset()
        songBPM = nil
    }

    private func syncJamAlong() {
        if jamAlong {
            if let key = songKey?.key { studio.settings.scaleLock = key }
        } else {
            studio.settings.scaleLock = nil
        }
    }

    /// Stops the studio's sound (after the last notes ring out) and the ambient music.
    public func stopStudio() {
        if isDreaming { toggleDream() }
        if studio.isRunning { studio.stopSoon() }
    }

    /// Locks the keyboard for a minute so it can be wiped. Needs Accessibility access.
    func cleanKeyboard() {
        // Something needs an answer first; its alert would cover the Unlock button.
        guard alerts.current?.isUrgent != true else { NSSound.beep(); return }
        guard keyboardLock.lock() else {
            DocumentWindowDrag.requestAccess()
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
            return
        }
        collapse()
        receive(.cleaning(until: Date().addingTimeInterval(KeyboardLock.duration)))
    }

    /// Checks every ten seconds whether it's time to rest your eyes; not at all when switched off.
    private func syncBreakNudge() {
        let minutes = settings.breakNudgeMinutes
        // Called for any setting: only this one starts the count again.
        guard minutes != nudgeMinutes else { return }
        nudgeMinutes = minutes
        breakTask?.cancel()
        guard minutes > 0 else { return }
        breakTask = Task { [weak self] in
            var nudge = BreakNudge()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10), tolerance: .seconds(2))
                guard !Task.isCancelled, let self else { return }
                let busy = self.calls.session != nil || self.timer.isActive
                if nudge.isDue(now: Date(), every: TimeInterval(minutes * 60), idle: PipLayer.secondsSinceInput(), busy: busy) {
                    self.receive(.restEyes)
                }
            }
        }
    }

    /// One press starts a voice memo, the next saves it and puts it in the tray.
    public func toggleVoiceMemo() {
        if memo.isRecording {
            if let url = memo.stop() { keepFile(url) }
            return
        }
        Task { @MainActor in
            await memo.start()
            if memo.isRecording {
                Haptics.perform(enabled: settings.hapticsEnabled)
            } else {
                // No microphone access: System Settings is where it's given.
                NSSound.beep()
                if memo.denied, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    /// Shows a file Peeko made: in the tray, or in Finder when the tray is switched off.
    func keepFile(_ url: URL) {
        if settings.trayEnabled { addToTray([url]) } else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    /// Drag over part of the screen: the picture goes to the tray, or only its text to the clipboard.
    public func grabScreen(textOnly: Bool = false) {
        guard !isGrabbing else { return }
        // Without it macOS hands over a picture of the bare desktop. Asking opens System Settings.
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { return }
        isGrabbing = true
        collapse()
        Task {
            let folder = textOnly ? FileManager.default.temporaryDirectory : ScreenGrab.folder
            let picture = await ScreenGrab.area(to: folder)
            isGrabbing = false
            guard let picture else { return }
            guard textOnly else { return keepFile(picture) }
            let text = await TextRecognizer.text(in: (try? Data(contentsOf: picture)) ?? Data())
            try? FileManager.default.removeItem(at: picture)
            if let text { copy(text) }
            receive(.shortcut(name: text == nil ? String(localized: "Read text") : String(localized: "Text copied"), succeeded: text != nil))
        }
    }

    /// Does what was picked in Ask.
    public func run(_ offer: AskOffer) {
        Haptics.perform(enabled: settings.hapticsEnabled)
        switch offer {
        case .result(_, let answer): copy(answer); ask.finish(String(localized: "Copied \(answer)"))
        case .timer(let seconds): ask.reset(); startTimer(seconds); collapse()
        case .focus: ask.reset(); startSession(.focus); collapse()
        case .todo(let title): ask.finish(todos.add(title) ? String(localized: "Added to your to-dos") : String(localized: "Your to-do list is full. Tick something off first."))
        case .note(let text): notes.append(text); ask.finish(String(localized: "Added to Notes"))
        case .tool(let item): ask.reset(); open(item)
        case .app(let app): ask.reset(); collapse(); NSWorkspace.shared.open(app.url)
        case .file(let url): ask.reset(); collapse(); NSWorkspace.shared.open(url)
        case .clip(let entry): clipboard.copy(entry); ask.finish(String(localized: "Copied"))
        case .grabText: ask.reset(); grabScreen(textOnly: true)
        case .question(let text): ask.ask(text)
        }
    }

    /// Saves what was said as a text file beside the voice memos.
    public func saveTranscript() {
        guard let url = try? captions.save(to: memo.folder) else { NSSound.beep(); return }
        keepFile(url)
    }

    /// Starts or stops the generative ambient music: soft notes from the pentatonic scale of the
    /// song's key (or C major), drifting in and out every second or two, forever different.
    public func toggleDream() {
        if isDreaming {
            dreamTask?.cancel()
            dreamTask = nil
            isDreaming = false
            studio.releaseAll()
            return
        }
        isDreaming = true
        studio.settings.patch = SynthPreset.dream.patch
        studio.space = 0.8
        dreamTask = Task { @MainActor [weak self] in
            var random = SystemRandomNumberGenerator()
            while !Task.isCancelled, let self {
                let key = self.studio.settings.scaleLock ?? self.songKey?.key ?? MusicKey(root: 0, minor: false)
                let step = key.pentatonic.randomElement(using: &random) ?? 0
                let note = 48 + key.root + step + 12 * Int.random(in: 0...2, using: &random)
                self.studio.noteOn(note)
                let hold = Double.random(in: 0.8...2.4, using: &random)
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(hold))
                    self?.studio.noteOff(note)
                }
                try? await Task.sleep(for: .seconds(Double.random(in: 0.6...1.8, using: &random)))
            }
        }
    }


    private func observeSettings() {
        withObservationTracking {
            _ = settings.pausedMediaLinger
            _ = settings.nowPlayingAppMode
            _ = settings.nowPlayingApps
            _ = settings.airDropEnabled
            _ = settings.trayEnabled
            _ = settings.mirrorEnabled
            _ = settings.clipboardEnabled
            _ = settings.clipboardReadsImages
            _ = settings.notesEnabled
            _ = settings.downloadsEnabled
            _ = settings.agentApprovals
            _ = settings.agentFinishedAlerts
            _ = settings.agentWatchesTranscript
            _ = settings.remindersEnabled
            _ = settings.headphoneAlertsEnabled
            _ = settings.networkAlertsEnabled
            _ = settings.breakNudgeMinutes
            _ = settings.weatherEnabled
            _ = settings.clipboardLimit
            _ = settings.weatherCity
            _ = settings.weatherUsesLocation
            _ = settings.statsEnabled
            _ = settings.keyboardShortcutsEnabled
            _ = settings.checksForUpdates
            _ = settings.installsUpdatesAutomatically
            _ = settings.aiUsageEnabled
            _ = settings.aiUsageInNotch
            _ = settings.inboxEnabled
            _ = settings.cardsEnabled
            _ = settings.captionsLanguage
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.nowPlaying.lingerDuration = self.settings.pausedMediaLinger
                self.nowPlaying.appFilter = self.settings.mediaAppFilter
                if !self.acceptsFileDrops {
                    self.isFileDragNear = false
                    self.setTargeted(nil, false)
                }
                if case .tray = self.expandTarget, !self.settings.trayEnabled { self.collapse() }
                if case .mirror = self.expandTarget, !self.settings.mirrorEnabled { self.collapse() }
                if case .clipboard = self.expandTarget, !self.settings.clipboardEnabled { self.collapse() }
                if case .notes = self.expandTarget, !self.settings.notesEnabled { self.collapse() }
                if self.settings.remindersEnabled { self.reminders.start() } else { self.reminders.stop() }
                if self.settings.headphoneAlertsEnabled { self.audioRoute.start() } else { self.audioRoute.stop() }
                if self.settings.networkAlertsEnabled { self.network.start() } else { self.network.stop() }
                self.syncBreakNudge()
                self.syncWeather()
                self.clipboard.setLimit(self.settings.clipboardLimit)
                self.syncStatsSampling()
                if self.settings.keyboardShortcutsEnabled { self.hotKeys.register() } else { self.hotKeys.unregister() }
                self.updater.installsAutomatically = self.settings.checksForUpdates && self.settings.installsUpdatesAutomatically
                if self.settings.checksForUpdates { self.updater.startAutomaticChecks() } else { self.updater.stopAutomaticChecks() }
                self.agents.enabledKinds = self.settings.agentApprovals
                self.agents.watchesTranscripts = self.settings.agentWatchesTranscript
                if self.settings.agentApprovalsEnabled {
                    self.agents.start()
                    self.refreshAgentHooks()
                } else {
                    self.agents.stop()
                }
                if self.settings.downloadsEnabled {
                    self.downloads.start()
                    self.downloadProgress.start()
                } else {
                    self.downloads.stop()
                    self.downloadProgress.stop()
                }
                self.clipboard.readsTextInImages = self.settings.clipboardReadsImages
                if self.settings.clipboardEnabled {
                    self.clipboard.start()
                } else {
                    self.clipboard.stop()
                }
                if self.settings.inboxEnabled { self.inbox.start() } else { self.inbox.stop(); self.inbox.clear() }
                if self.settings.cardsEnabled { self.cards.start() } else { self.cards.stop() }
                self.captions.language = self.settings.captionsLanguage
                self.syncAIUsageRefreshes()
                if !self.settings.aiUsageLive, case .nook(.aiUsage) = self.expandTarget { self.collapse() }
                self.observeSettings()
            }
        }
    }
}
