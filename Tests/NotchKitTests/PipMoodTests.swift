import AppKit
import SwiftUI
import Testing
@testable import NotchKit

@Suite @MainActor
struct PipMoodTests {
    private let noon = Date(timeIntervalSince1970: 1_800_000_000)

    private func mood(hovering: Bool = false, celebrated: Bool = false, hour: Int = 14, idle: TimeInterval = 5, awake: Bool = false,
                      hot: Bool = false, reaction: Pip.Mood = .happy, dragging: Bool = false, hovered: TimeInterval = 0,
                      minute: Int = 1, music: Bool = false, freezing: Bool = false) -> Pip.Mood {
        Pip.mood(hovering: hovering, celebratedAt: celebrated ? noon : nil, now: noon.addingTimeInterval(1), hour: hour,
                 secondsSinceInput: idle, keptAwake: awake, hot: hot, reaction: reaction, draggingFile: dragging,
                 hoveredFor: hovered, minute: minute, music: music, freezing: freezing)
    }

    @Test func newMoodsAndTheirOrder() {
        #expect(mood(hovering: true, dragging: true) == .eager, "a dragged file beats everything")
        #expect(mood(hovering: true, hovered: 0.5) == .curious)
        #expect(mood(hovering: true, hovered: 2) == .loved)
        #expect(mood(celebrated: true, reaction: .sorry) == .sorry)
        #expect(mood(celebrated: true, reaction: .perky) == .perky)
        #expect(mood(hour: 23, minute: 15) == .yawning)
        #expect(mood(hour: 23, awake: true, minute: 15) == .awake, "Keep Awake is on: no yawning")
        #expect(mood(minute: 7, freezing: true) == .chilly)
        #expect(mood(minute: 8, freezing: true) == .awake, "a glance now and then, not all winter")
        #expect(mood(idle: 90, music: true) == .grooving)
        #expect(mood(idle: 90) == .bored)
        #expect(mood(idle: 400) == .asleep)
        #expect(mood(hot: true, music: true) == .hot, "the Mac's health beats small talk")
    }

    @Test func alertsPickAFace() {
        #expect(IslandModel.pipReaction(to: .charging(level: 40, isCharging: true)) == .perky)
        #expect(IslandModel.pipReaction(to: .charging(level: 40, isCharging: false)) == nil)
        #expect(IslandModel.pipReaction(to: .shortcut(name: "x", succeeded: false)) == .sorry)
        #expect(IslandModel.pipReaction(to: .shortcut(name: "x", succeeded: true)) == .happy)
    }

    /// The file tools run off the right edge: an up-and-down scroll has to reach the last ones.
    @Test func sidewaysRowsScrollWithAWheel() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ScrollView(.horizontal) {
            HStack { ForEach(0..<10, id: \.self) { Button("Tool \($0)") {}.frame(width: 100, height: 60) } }
        }.frame(width: 200, height: 80))
        window.layoutIfNeeded()
        let scroll = try #require(IslandWindowController.sidewaysScroller(at: CGPoint(x: 60, y: 40), in: window))
        IslandWindowController.scroll(scroll, by: -150)
        #expect(scroll.contentView.bounds.minX == 150)
        IslandWindowController.scroll(scroll, by: -10_000)
        #expect(abs(scroll.contentView.bounds.maxX - (scroll.documentView?.frame.width ?? 0)) < 1, "stops at the end")
        IslandWindowController.scroll(scroll, by: 10_000)
        #expect(scroll.contentView.bounds.minX == 0)
    }

    /// Every face, for looking at.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PEEKO_DEMO_DIR"] != nil))
    func drawEveryMood() throws {
        let sheet = LazyVGrid(columns: Array(repeating: GridItem(.fixed(150)), count: 5), spacing: 20) {
            ForEach(Pip.Mood.allCases, id: \.self) { mood in
                VStack {
                    PipFace(mood: mood, scale: 2.4, tint: .white, ear: 50, gap: 20, paused: true).frame(height: 44)
                    Text(mood.rawValue).foregroundStyle(.gray)
                }
            }
        }.padding(20).background(.black)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        let image = try #require(renderer.nsImage?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PEEKO_DEMO_DIR"]!)
        try image.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("moods.png"))
    }
}

@Suite("3.3 features") @MainActor
struct ThreeThreeTests {
    private func store() -> SettingsStore {
        SettingsStore(defaults: UserDefaults(suiteName: "peeko.tests.\(UUID().uuidString)")!)
    }

    @Test func mutedMicAndNewReactions() {
        #expect(IslandModel.pipReaction(to: .network(online: false)) == .sorry)
        #expect(IslandModel.pipReaction(to: .network(online: true)) == .happy)
        #expect(IslandModel.pipReaction(to: .restEyes) == .refreshed)
        #expect(IslandModel.pipReaction(to: .upcomingEvent(title: "x", minutes: 5, join: nil)) == .expectant)
        #expect(Pip.mood(hovering: false, celebratedAt: nil, now: .now, hour: 3, secondsSinceInput: 0, micMuted: true) == .hushed,
                "a forgotten mute is worth seeing even at night")
    }

    @Test func breakNudgeWaitsForAPauseAndCountsTimeAway() {
        var nudge = BreakNudge()
        let start = Date(timeIntervalSince1970: 0)
        func tick(_ seconds: Double, idle: Double, busy: Bool = false) -> Bool {
            nudge.isDue(now: start.addingTimeInterval(seconds), every: 1200, idle: idle, busy: busy)
        }
        var fired: [Double] = []
        for t in stride(from: 0.0, through: 1200, by: 10) where tick(t, idle: 0) { fired.append(t) }
        #expect(fired.isEmpty, "still typing")
        #expect(!tick(1210, idle: 5, busy: true), "on a call")
        #expect(tick(1220, idle: 5))
        #expect(!tick(1230, idle: 5), "once, then the count starts again")
        #expect(!tick(1240, idle: 200), "away: that was a break")
        for t in stride(from: 1250.0, through: 2430, by: 10) where tick(t, idle: 5) { fired.append(t) }
        #expect(fired.isEmpty)
        #expect(!tick(9000, idle: 5), "the Mac slept in between")
    }

    @Test func shortDropsAreNotMentioned() async throws {
        let network = NetworkMonitor()
        var said: [Bool] = []
        network.onChange = { said.append($0) }
        network.pathChanged(online: false, patience: .milliseconds(200))
        network.pathChanged(online: true, patience: .milliseconds(200))
        try await Task.sleep(for: .milliseconds(400))
        #expect(said.isEmpty)
        // Waits for each word rather than a fixed moment, so a busy Mac doesn't fail it.
        for online in [false, true] {
            network.pathChanged(online: online, patience: .zero)
            for _ in 0..<100 where said.last != online { try await Task.sleep(for: .milliseconds(20)) }
        }
        #expect(said == [false, true])
    }

    @Test func focusGuardHidesOnlyPickedAppsWhileFocusing() {
        let settings = store()
        settings.focusHiddenApps = ["com.example.chat"]
        let model = IslandModel(settings: settings)
        #expect(!model.focusGuard.shouldHide("com.example.chat"), "no session")
        model.timer.start(duration: 600, mode: .focus)
        #expect(model.focusGuard.shouldHide("com.example.chat"))
        #expect(!model.focusGuard.shouldHide("com.example.mail"))
        model.timer.pause()
        #expect(!model.focusGuard.shouldHide("com.example.chat"), "paused")
        model.timer.resume()
        model.focusGuard.allow("com.example.chat")
        #expect(!model.focusGuard.shouldHide("com.example.chat"), "opened anyway")
        model.timer.cancel()
    }

    @Test func settingsTravelWithoutAnythingPrivate() throws {
        let from = store()
        from.appearance.theme = .neon
        from.breakNudgeMinutes = 30
        from.agentApprovals = [.claude]
        from.defaults.set("secret", forKey: "notes.text")
        from.defaults.set(["clip"], forKey: "clipboard.pinned")
        let data = try SettingsBackup.export(from: from.defaults)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("secret") && !text.contains("clipboard.pinned") && !text.contains("agentApproval"))
        let to = store().defaults
        #expect(SettingsBackup.restore(data, into: to))
        let restored = SettingsStore(defaults: to)
        #expect(restored.appearance.theme == .neon)
        #expect(restored.breakNudgeMinutes == 30)
        #expect(restored.agentApprovals.isEmpty)
        #expect(!SettingsBackup.restore(Data("hello".utf8), into: to))
        // A file someone edited: only known keys get in, and odd values fall back.
        let odd = try PropertyListSerialization.data(fromPropertyList: ["PeekoSettings": 1, "values": ["notes.text": "x", "alert.breakNudge": "lots", "timer.focusMinutes": -4]] as [String: Any], format: .xml, options: 0)
        #expect(SettingsBackup.restore(odd, into: to))
        #expect(to.string(forKey: "notes.text") == nil)
        #expect(SettingsStore(defaults: to).breakNudgeMinutes == 0)
        #expect(SettingsStore(defaults: to).focusMinutes == 25)
    }
}
