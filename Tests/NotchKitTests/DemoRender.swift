import AppKit
import SwiftUI
import Testing
@testable import NotchKit

/// Frames for the demo video: the real notch views with a song, lyrics, events and weather in
/// them. Runs only when PEEKO_DEMO_DIR is set; otherwise it's a no-op.
@MainActor
@Suite("Demo frames")
struct DemoRender {
    private let folder = ProcessInfo.processInfo.environment["PEEKO_DEMO_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }

    /// A made-up song with made-up lyrics.
    private static let lyrics = SyncedLyrics(lrc: """
    [00:10.00] Neon on the window, the city humming low
    [00:14.00] Every light's a heartbeat, every street's a glow
    [00:18.00] Hold the night a little longer
    [00:22.00] We don't have to go
    [00:24.50]
    [00:30.00] We don't have to go
    """)!

    private static func artwork() -> Data {
        let image = NSImage(size: NSSize(width: 600, height: 600), flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 1, green: 0.36, blue: 0.62, alpha: 1), NSColor(red: 0.42, green: 0.2, blue: 0.9, alpha: 1)])!
                .draw(in: rect, angle: -60)
            NSColor(white: 1, alpha: 0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: 330, y: 330, width: 160, height: 160)).fill()
            NSColor(red: 0.1, green: 0.05, blue: 0.25, alpha: 0.55).setFill()
            for i in 0..<6 {
                NSBezierPath(rect: NSRect(x: 60 + i * 80, y: 60, width: 46, height: 90 + (i * 53) % 170)).fill()
            }
            return true
        }
        let tiff = image.tiffRepresentation!
        return NSBitmapImageRep(data: tiff)!.representation(using: .png, properties: [:])!
    }

    /// A week of London weather from now, in Open-Meteo's shape.
    private static func forecastJSON(now: Date) -> Data {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let start = calendar.startOfDay(for: now)
        let hourFormat = DateFormatter(), dayFormat = DateFormatter()
        hourFormat.dateFormat = "yyyy-MM-dd'T'HH:00"
        dayFormat.dateFormat = "yyyy-MM-dd"
        var times: [String] = [], temps: [Double] = [], codes: [Int] = [], rain: [Int] = [], isDay: [Int] = []
        for hour in 0..<(48) {
            let time = start.addingTimeInterval(Double(hour) * 3600)
            let h = hour % 24
            times.append(hourFormat.string(from: time))
            temps.append(5 + 5 * sin(Double(h - 8) / 24 * .pi * 2) + (hour > 24 ? 1 : 0))
            codes.append([2, 2, 3, 3, 61, 61, 3, 2][h / 3])
            rain.append([5, 5, 10, 20, 60, 55, 25, 10][h / 3])
            isDay.append(h >= 8 && h < 16 ? 1 : 0)
        }
        let days = (0..<7).map { dayFormat.string(from: start.addingTimeInterval(Double($0) * 86400)) }
        let json: [String: Any] = [
            "utc_offset_seconds": TimeZone.current.secondsFromGMT(for: now),
            "current": ["temperature_2m": 9.0, "weather_code": 2, "is_day": 1, "uv_index": 1.0],
            "hourly": ["time": times, "temperature_2m": temps, "weather_code": codes, "precipitation_probability": rain, "is_day": isDay],
            "daily": ["time": days, "weather_code": [2, 61, 3, 0, 1, 61, 2], "temperature_2m_max": [11.0, 10, 9, 12, 13, 9, 10],
                      "temperature_2m_min": [4.0, 5, 3, 2, 4, 6, 5], "precipitation_probability_max": [55, 80, 30, 5, 10, 70, 20],
                      "sunrise": days.map { $0 + "T07:38" }, "sunset": days.map { $0 + "T15:58" }, "uv_index_max": Array(repeating: 1.2, count: 7)],
        ]
        return try! JSONSerialization.data(withJSONObject: json)
    }

    /// ImageRenderer draws AppKit-backed views (the scrolling title, music bars, menus) as yellow
    /// placeholders, so most frames draw a real window's layers instead.
    private static func layerPNG(_ view: some View, size: CGSize) async -> Data? {
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: 0), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        window.contentView = hosting
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try? await Task.sleep(for: .milliseconds(200))
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext, let layer = hosting.layer else { return nil }
        // Layers draw bottom-up; the bitmap is top-down.
        context.translateBy(x: 0, y: size.height * 2)
        context.scaleBy(x: 2, y: -2)
        layer.render(in: context)
        return bitmap.representation(using: .png, properties: [:])
    }

    /// Liquid Glass blurs what's behind the window, which a layer render can't capture (it comes
    /// out black), so Glass frames keep ImageRenderer. shortcut: their scrolling title still
    /// shows a placeholder; capture the screen if Glass frames with music matter.
    private static func imageRendererPNG(_ view: some View) -> Data? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.nsImage?.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }
    }

    @Test func frames() async throws {
        guard let folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let now = Date()
        let defaults = UserDefaults(suiteName: "demo-\(UUID().uuidString)")!
        let picks = PicksStore(defaults: defaults)
        picks.addCountdown("Algorithms exam", date: now.addingTimeInterval(86400 * 9))
        picks.addCountdown("Trip home", date: now.addingTimeInterval(86400 * 26))
        for hex in ["#FF5C9E", "#6B33E6", "#FFB703", "#219EBC", "#2B2D42"] { picks.add(PickedColor(hex: hex)!) }
        let model = IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil, defaults: nil),
                                notes: NotesStore(defaults: defaults), picks: picks)
        model.screen = .sample
        model.settings.appearance.companion = true
        let display = DisplayContext()
        display.id = model.activeDisplayID
        display.metrics = .sample

        // PEEKO_DEMO_ONLY="0,1" renders only names starting so: two runs side by side take half the time.
        let only = ProcessInfo.processInfo.environment["PEEKO_DEMO_ONLY"]?.split(separator: ",") ?? [""]
        func shot(_ name: String, theme: NotchTheme = .black) async throws {
            guard only.contains(where: { name.hasPrefix($0) }) else { return }
            model.settings.appearance.theme = theme
            try await Task.sleep(for: .milliseconds(150))  // let observers and layout settle
            let layout = model.layout(onDisplay: display.id, metrics: display.metrics)
            let view = ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(red: 0.2, green: 0.24, blue: 0.42), Color(red: 0.5, green: 0.3, blue: 0.48)], startPoint: .top, endPoint: .bottom)
                IslandRootView(model: model, display: display)
            }
            .frame(width: layout.canvasSize.width, height: layout.canvasSize.height)
            .environment(\.colorScheme, .dark)
            guard let png = theme == .glass || theme == .neon ? Self.imageRendererPNG(view) : await Self.layerPNG(view, size: layout.canvasSize) else {
                Issue.record("couldn't render \(name)")
                return
            }
            try png.write(to: folder.appendingPathComponent(name + ".png"))
        }

        // Resting, with Pip.
        try await shot("01-rest")

        // A song with lyrics. The lyrics are put in the cache first, so nothing is looked up.
        func play(at elapsed: TimeInterval) {
            let info = NowPlayingInfo(title: "Neon Window", artist: "Juno Vale", album: "Night Shift", duration: 194,
                                      elapsed: elapsed, sampledAt: Date(), playbackRate: 1, isPlaying: true,
                                      bundleIdentifier: "com.spotify.client")
            if let key = LyricsLookup.Key(info) { model.lyrics.cache[key] = .some(Self.lyrics) }
            model.nowPlaying.apply(info, artworkData: Self.artwork(), accent: ColorMath.RGB(red: 1, green: 0.36, blue: 0.62), settled: true)
        }
        play(at: 11)
        try await Task.sleep(for: .milliseconds(400))
        try await shot("02-music-a")
        play(at: 15); try await shot("02-music-b")
        play(at: 19); try await shot("02-music-c")
        model.expand(.activity(.nowPlaying))
        play(at: 23); try await shot("03-music-expanded")
        // The lyrics page, in every theme, mid-line so the sweep shows.
        model.showsLyricsPage = true
        for theme in NotchTheme.allCases {
            play(at: 15.2)
            try await shot("03-lyrics-page-\(theme.rawValue)", theme: theme)
        }
        play(at: 25); try await shot("03-lyrics-page-break")
        for (name, at) in [("a", 11.0), ("b", 15.0), ("c", 19.0)] {
            play(at: at); try await shot("03-page-\(name)")
        }
        // A Korean song with Latin letters on: every tool shows, and the column must still fit.
        let korean = NowPlayingInfo(title: "밤하늘", artist: "Juno Vale", album: "Night Shift", duration: 180, elapsed: 15,
                                    sampledAt: Date(), playbackRate: 1, isPlaying: true, bundleIdentifier: "com.spotify.client")
        if let key = LyricsLookup.Key(korean) {
            model.lyrics.cache[key] = .some(SyncedLyrics(lrc: "[00:10.00] 너를 사랑해 오늘 밤에\n[00:14.00] 우리 함께 춤을 춰요\n[00:18.00] 별빛 아래서\n[00:22.00] 영원히")!)
        }
        model.settings.romanizeLyrics = true
        model.nowPlaying.apply(korean, artworkData: Self.artwork(), accent: ColorMath.RGB(red: 1, green: 0.36, blue: 0.62), settled: true)
        try await shot("03-lyrics-page-korean")
        model.settings.romanizeLyrics = false
        model.showsLyricsPage = false
        model.collapse()

        // Home: the next event and a timer. Showing Home checks calendar access again, so the
        // events go in after.
        model.showTab(.home)
        try await Task.sleep(for: .milliseconds(200))
        model.calendar.access = .granted
        model.calendar.events = [
            CalendarEvent(id: "1", title: "Group project stand-up", start: now.addingTimeInterval(14 * 60), end: now.addingTimeInterval(44 * 60),
                          color: ColorMath.RGB(red: 0.3, green: 0.6, blue: 1), joinURL: URL(string: "https://meet.google.com/abc-defg-hij"), joinProvider: .meet),
            CalendarEvent(id: "2", title: "Algorithms lecture", start: now.addingTimeInterval(3 * 3600), end: now.addingTimeInterval(4 * 3600),
                          color: ColorMath.RGB(red: 1, green: 0.6, blue: 0.2)),
        ]
        try await shot("04-home")
        model.settings.appearance.nookLayout = .elongated
        try await shot("04-home-elongated")
        model.settings.appearance.nookLayout = .standard

        // Weather.
        let forecast = WeatherAPI.forecast(from: Self.forecastJSON(now: now), city: "London", now: now)
        model.settings.weatherCity = "London"
        model.settings.weatherEnabled = true
        model.weather.forecast = forecast
        model.weather.status = .ready
        model.weather.updatedAt = now
        model.open(.weather)
        try await Task.sleep(for: .milliseconds(300))
        model.weather.forecast = forecast
        model.weather.status = .ready
        try await shot("05-weather")

        // Pomodoro with a streak.
        var log = FocusLog()
        for day in 1...4 { log.add(minutes: 50, on: now.addingTimeInterval(Double(-day) * 86400)) }
        log.add(minutes: 75, on: now)
        model.settings.focusLog = log
        model.open(.timer)
        model.timerPanelMode = .focus
        try await shot("06-focus")
        model.collapse()

        // A focus session running beside the music, then a script saying its build is done.
        model.startSession(.focus)
        try await shot("07-timer-compact")
        model.receive(.shortcut(name: "Build", succeeded: true))
        try await Task.sleep(for: .milliseconds(300))
        try await shot("08-build-done")
        model.dismissAlert()
        model.cancelTimer()
        model.collapse()

        // Countdowns, colours, clipboard, stats.
        model.open(.countdowns); try await shot("09-countdowns")
        model.open(.colors); try await shot("10-colors")
        for (text, app) in [("git commit -m \"Peeko 2.7\"", "Terminal"), ("https://github.com/TheQuietGuy/Peeko", "Safari"), ("Meet at the library at 4?", "Messages")] {
            _ = model.clipboard.history.add(text, appName: app)
        }
        model.showTab(.clipboard); try await shot("11-clipboard")

        // The tray, its tools, a question and an answer.
        let samples = folder.appendingPathComponent("samples")
        try FileManager.default.createDirectory(at: samples, withIntermediateDirectories: true)
        let files = ["Lecture notes.pdf", "Holiday clip.mov", "Beach photo.jpg"].map { samples.appendingPathComponent($0) }
        for file in files { try Data("sample".utf8).write(to: file) }
        model.showTab(.tray); try await shot("20-tray-empty")
        model.tray.add(files); try await Task.sleep(for: .milliseconds(400)); try await shot("20-tray-files")
        for (name, file) in zip(["pdf", "video", "image"], files) {
            model.tray.removeAll(); model.tray.add([file]); try await Task.sleep(for: .milliseconds(300)); try await shot("20-tray-\(name)")
        }
        try await shot("20-tray-image-brutal", theme: .brutal)
        model.tray.removeAll(); model.tray.add(files)
        for (name, file) in zip(["pdf", "video", "image"], files) {
            model.toolbox = .init(urls: [file]); try await shot("21-tools-\(name)")
        }
        for theme in NotchTheme.allCases where theme != .black {
            model.toolbox = .init(urls: [files[2]]); try await shot("21-tools-image-\(theme.rawValue)", theme: theme)
        }
        model.toolbox = .init(urls: files); try await shot("21-tools-mixed")
        model.toolbox = .init(urls: [URL(fileURLWithPath: "/tmp/Film.mkv")]); try await shot("21-tools-mkv")
        model.toolbox = .init(urls: []); try await shot("21-tools-text")
        for (tool, file) in [(FileTool.convert, files[0]), (.watermark, files[2]), (.trim, files[1]), (.changeSpeed, files[1]), (.resizeImage, files[2]), (.rename, files[2])] {
            model.toolbox = .init(urls: [file]); model.pick(tool); try await shot("22-form-\(tool.rawValue)")
        }
        model.toolbox = .init(urls: []); model.pick(.wordCount)
        model.tray.run(.wordCount, on: [], values: ["The quick brown fox jumps over the lazy dog."])
        try await Task.sleep(for: .milliseconds(300)); try await shot("23-result")
        model.toolbox = nil; model.tray.clearToolResult()
        model.open(.stats)
        try await Task.sleep(for: .seconds(4.2))  // two readings, so there's something to show
        try await shot("12-stats")

        // 3.0's new panels.
        model.showTab(.launcher); try await Task.sleep(for: .seconds(1)); try await shot("14-launcher")
        try await shot("14-launcher-glyph", theme: .glyph); model.settings.appearance.theme = .black
        model.isEditingShortcuts = true; try await shot("14-launcher-edit"); model.isEditingShortcuts = false
        model.showTab(.arcade); try await shot("15-arcade", theme: .neon)
        model.notes.setText("Hi everyone, thanks for joining. Today: the Neon Fun update, ten new features, and a new look for every theme.")
        model.showTab(.prompter); try await shot("16-prompter", theme: .neon)

        // 3.2's studio and visualizer.
        model.showTab(.studio)
        for mode in StudioMode.allCases {
            model.studioMode = mode
            try await shot("18-studio-\(mode.rawValue)")
        }
        model.studioMode = .synth
        try await shot("18-studio-synth-neon", theme: .neon)
        // A made-up song shape: strong bass, a vocal hump, falling highs.
        let wide: [Double] = (0..<32).map { i in
            let x = Double(i)
            let bass: Double = 0.6 * exp(-x / 6)
            let voice: Double = 0.3 * exp(-(x - 14) * (x - 14) / 18)
            return 0.25 + bass + voice * (i % 3 == 0 ? 0.6 : 1)
        }
        let frame = SystemAudioTap.Frame(bars: Array(wide.prefix(6)), wide: wide.map { min($0, 1) }, chroma: [1, 0.1, 0.6, 0.1, 0.9, 0.5, 0.1, 0.9, 0.1, 0.5, 0.1, 0.4])
        for i in 0..<30 { model.hear(frame, at: Double(i) / 30) }
        model.showTab(.visualizer)
        for style in VisualizerStyle.allCases {
            UserDefaults.standard.set(style.rawValue, forKey: "visualizer.style")
            try await shot("19-visualizer-\(style.rawValue)")
        }
        UserDefaults.standard.removeObject(forKey: "visualizer.style")

        // The same Home in each theme.
        model.showTab(.home)
        try await Task.sleep(for: .milliseconds(200))
        model.calendar.access = .granted
        for theme in NotchTheme.allCases { try await shot("13-theme-\(theme.rawValue)", theme: theme) }
        // Big numbers in each theme's display style.
        model.showTab(.weather)
        for theme in NotchTheme.allCases { try await shot("17-numbers-\(theme.rawValue)", theme: theme) }
        model.collapse()

        // 3.5: captions, Ask, the inbox, cards and arranging.
        var words = Transcript()
        for (index, line) in ["Welcome back, everyone. Today we look at how glaciers shape a valley.", "Ice is heavy, and it moves a few centimetres a day.",
                              "Over thousands of years that is enough to carve rock.", "The exam covers chapters four to six, and it is on Friday the ninth of January."].enumerated() {
            words.hear(line, isFinal: true, at: now.addingTimeInterval(Double(index) * 40))
        }
        words.hear("Please bring a calculator and", isFinal: false)
        model.captions.pretend(words)
        for theme in NotchTheme.allCases { try await shot("30-captions-closed-\(theme.rawValue)", theme: theme) }
        model.showTab(.captions); try await shot("30-captions-open"); try await shot("30-captions-open-brutal", theme: .brutal)
        model.captions.pretend(Transcript(), state: .off); try await shot("30-captions-empty")
        model.collapse()
        model.showTab(.ask); try await shot("31-ask-empty")
        for (name, query) in [("sum", "18% of 240"), ("convert", "5 km in miles"), ("timer", "timer 25"), ("tool", "ca"), ("question", "what should I pack for a ski trip?")] {
            model.ask.query = query; try await shot("31-ask-\(name)")
        }
        model.ask.query = "18% of 240"; try await shot("31-ask-glyph", theme: .glyph); try await shot("31-ask-brutal", theme: .brutal)
        model.ask.reset()
        model.showTab(.inbox); try await shot("32-inbox-off")
        model.settings.inboxEnabled = true
        let banners = [("Mail", "Rosa", "The slides are ready. Can you look at page four before lunch?"), ("Messages", "Study group", "Library at 5?"), ("Calendar", "Dentist", "Tomorrow at 09:30")]
        for (index, banner) in banners.enumerated() {
            model.inbox.receive([InboxItem(id: "\(index)", description: "\(banner.0), \(banner.1), \(banner.2)", title: banner.1, subtitle: nil, body: banner.2, at: now)!])
        }
        let cards = [##"{"title": "Photo backup", "detail": "420 of 900 photos", "progress": 0.47, "symbol": "externaldrive", "color": "#30D158"}"##,
                     #"{"title": "Website", "detail": "Published in 48 seconds", "state": "done"}"#]
        model.cards.pretend(cards.enumerated().map { ScriptCard(id: "\($0.offset)", json: Data($0.element.utf8), updated: now)! })
        try await shot("32-inbox"); try await shot("32-inbox-brutal", theme: .brutal); try await shot("32-inbox-glyph", theme: .glyph)
        model.collapse(); try await shot("33-card-closed")
        model.cards.pretend([])
        model.showTab(.arrange); for theme in NotchTheme.allCases { try await shot("34-arrange-\(theme.rawValue)", theme: theme) }
        model.collapse()

        // 3.3's alerts, and its settings.
        let cleaning = IslandAlert.cleaning(until: Date().addingTimeInterval(60))
        for (name, alert) in [("offline", IslandAlert.network(online: false)), ("online", .network(online: true)), ("rest-eyes", .restEyes),
                              ("hidden-app", .hiddenApp(name: "Messages", id: "com.apple.MobileSMS")), ("cleaning", cleaning)] {
            model.receive(alert)
            try await Task.sleep(for: .milliseconds(300))
            try await shot("24-\(name)")
            if alert == cleaning {
                for theme in NotchTheme.allCases where theme != .black { try await shot("24-cleaning-\(theme.rawValue)", theme: theme) }
            }
            model.dismissAlert()
        }
        model.settings.focusHiddenApps = ["com.apple.MobileSMS"]
        for (name, view) in [("activities", AnyView(ActivitiesSettingsView(settings: model.settings))),
                             ("appearance", AnyView(AppearanceSettingsView(settings: model.settings)))] {
            try await Self.layerPNG(view.frame(width: 640, height: 1200), size: CGSize(width: 640, height: 1200))?
                .write(to: folder.appendingPathComponent("25-settings-\(name).png"))
        }
    }
}
