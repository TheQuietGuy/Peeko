import AppKit
import Testing
@testable import NotchKit

@Suite("Ask")
struct AskEngineTests {
    @Test(arguments: [("12*(3+4)", 84.0), ("20% of 80", 16), ("2^3^2", 512), ("-2^2", -4), ("10 - 4 - 3", 3), ("5 x 3", 15), ("1,200 / 4", 300), ("7/2=", 3.5), ("2*-3", -6)])
    func worksOutSums(_ text: String, _ expected: Double) {
        #expect(AskEngine.calculate(text) == AskEngine.format(expected))
    }

    @Test(arguments: ["", "2026", "-5", "hello", "1/0", "3 +", "(2+3", "2026-12-27", "27/12/2026", "1..2+3", "()", "5 6 + 1 x"])
    func leavesTheRestAlone(_ text: String) {
        #expect(AskEngine.calculate(text) == nil)
    }

    @Test func manyBracketsDoNotCrash() {
        let deep = String(repeating: "(", count: 250) + "1+1" + String(repeating: ")", count: 247)
        _ = AskEngine.offers(for: deep)
    }

    @Test func convertsUnits() {
        #expect(AskEngine.convert("5 km in miles") == "3.10686 mi")
        #expect(AskEngine.convert("212f to c")?.hasPrefix("100 ") == true)
        #expect(AskEngine.convert("-40 c in f")?.hasPrefix("-40 ") == true)
        #expect(AskEngine.convert("5 km in kg") == nil)
        #expect(AskEngine.convert("5 cats in dogs") == nil)
    }

    @Test func readsTimers() {
        #expect(AskEngine.timer("timer 10") == 600)
        #expect(AskEngine.timer("10 min") == 600)
        #expect(AskEngine.timer("set a timer for 1h 30m") == 5400)
        #expect(AskEngine.timer("25 minute timer") == 1500)
        #expect(AskEngine.timer("10") == nil)
        #expect(AskEngine.timer("10 min walk to the station") == nil)
        #expect(AskEngine.timer("timer 0") == nil)
        #expect(AskEngine.timer("timer 48h") == nil)
    }

    @Test func theFirstOfferIsWhatYouMeant() {
        let safari = AskApp(name: "Safari", url: URL(fileURLWithPath: "/Applications/Safari.app"))
        let tools = LauncherItem.allCases
        #expect(AskEngine.offers(for: "saf", tools: tools, apps: [safari]).first == .app(safari))
        #expect(AskEngine.offers(for: "open weather", tools: tools, apps: [safari]).first == .tool(.weather))
        #expect(AskEngine.offers(for: "todo buy milk", tools: tools).first == .todo("buy milk"))
        #expect(AskEngine.offers(for: "what is a notch?", tools: tools).first == .question("what is a notch?"))
        #expect(AskEngine.offers(for: "  ").isEmpty)
    }

    @Test func aQuestionIsAlwaysOffered() {
        let clips = (0..<9).map { ClipboardHistory.Entry(id: UUID(), text: "note \($0)", appName: nil, copiedAt: Date()) }
        let offers = AskEngine.offers(for: "note", clips: clips, files: [URL(fileURLWithPath: "/tmp/note.txt"), URL(fileURLWithPath: "/tmp/note2.txt")])
        #expect(offers.count <= AskEngine.limit)
        #expect(offers.last == .question("note"))
    }

    @Test func longTextIsCutWithoutLosingAnything() {
        let text = (0..<200).map { "line \($0) " + String(repeating: "a", count: $0 * 3) }.joined(separator: "\n")
        let pieces = OnDeviceAI.pieces(text, limit: 300)
        #expect(pieces.allSatisfy { $0.count <= 300 && !$0.isEmpty })
        #expect(pieces.joined().filter { $0 != "\n" } == text.filter { $0 != "\n" })
        #expect(OnDeviceAI.pieces("").isEmpty)
    }
}

@MainActor
@Suite("Inbox")
struct InboxTests {
    private func item(_ id: String) -> InboxItem { InboxItem(id: id, description: "Mail, Hi, Body", title: "Hi", subtitle: nil, body: "Body", at: Date())! }

    @Test func readsABanner() {
        let item = InboxItem(id: "1", description: "Script Editor, Test, title, Sub, Hello", title: "Test, title", subtitle: "Sub", body: "Hello", at: Date())
        #expect(item?.app == "Script Editor")
        #expect(item?.title == "Test, title")
        #expect(item?.body == "Sub · Hello")
        #expect(InboxItem(id: "2", description: "Mail", title: nil, subtitle: nil, body: "", at: Date()) == nil)
        #expect(InboxItem(id: "", description: "Mail, Hi", title: "Hi", subtitle: nil, body: nil, at: Date()) == nil)
        let untitled = InboxItem(id: "3", description: "Mail, Hello", title: nil, subtitle: nil, body: "Hello", at: Date())
        #expect(untitled?.app == "Mail" && untitled?.title == "Mail")
    }

    @Test func keepsEachOnceAndOnlyTheLast() {
        let inbox = NotificationInbox()
        inbox.receive([item("a")])
        inbox.receive([item("a"), item("b")])
        #expect(inbox.items.map(\.id) == ["b", "a"] && inbox.unread == 2)
        // Notification Center opened: a whole list at once is old news.
        inbox.receive((0..<9).map { item("old\($0)") })
        #expect(inbox.items.count == 2)
        for index in 0..<80 { inbox.receive([item("n\(index)")]) }
        #expect(inbox.items.count == NotificationInbox.capacity)
        #expect(inbox.unread == NotificationInbox.capacity)
        inbox.markRead()
        inbox.clear()
        #expect(inbox.items.isEmpty && inbox.unread == 0)
    }
}

@MainActor
@Suite("Script cards")
struct ScriptCardTests {
    private func card(_ json: String) -> ScriptCard? { ScriptCard(id: "a.json", json: Data(json.utf8), updated: Date()) }

    @Test func readsAndLimitsACard() {
        let full = card(##"{"title": "Backup\nnow", "detail": "x", "progress": 7, "color": "#30D158", "url": "https://example.com"}"##)
        #expect(full?.title == "Backup now")
        #expect(full?.progress == 1)
        #expect(full?.link != nil && full?.color != nil)
        #expect(card(#"{"title": "  "}"#) == nil)
        #expect(card(#"{"detail": "no title"}"#) == nil)
        #expect(card("not json") == nil)
        #expect(card(#"{"title": "\#(String(repeating: "a", count: 70_000))"}"#) == nil)
        for bad in ["file:///etc/passwd", "http://example.com", "javascript:alert(1)", "peeko://timer"] {
            #expect(card(#"{"title": "a", "url": "\#(bad)"}"#)?.link == nil, "\(bad)")
        }
    }

    @Test func folderIsReadSafely() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cards-\(UUID().uuidString)")
        let secret = folder.deletingLastPathComponent().appendingPathComponent("secret-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: secret) }
        let store = ScriptCards(folder: folder)
        var finished: [String] = []
        store.onFinish = { finished.append($0.title) }
        store.start()
        defer { store.stop() }
        let file = folder.appendingPathComponent("a.json")
        func write(_ json: String, at seconds: TimeInterval) throws {
            try Data(json.utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: seconds)], ofItemAtPath: file.path)
            store.read()
        }
        try write(#"{"title": "Build", "progress": 0.5}"#, at: -30)
        #expect(store.cards.map(\.title) == ["Build"] && store.running != nil)
        // Half-written: the last good card stays.
        try write(#"{"title": "Bui"#, at: -20)
        #expect(store.cards.map(\.title) == ["Build"])
        try write(#"{"title": "Build", "state": "done"}"#, at: -10)
        #expect(finished == ["Build"] && store.running == nil)
        store.read()
        #expect(finished.count == 1)
        try Data(#"{"title": "Secret"}"#.utf8).write(to: secret)
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("link.json"), withDestinationURL: secret)
        store.read()
        #expect(store.cards.map(\.title) == ["Build"], "links aren't followed")
        for index in 0..<30 { try Data(#"{"title": "c\#(index)"}"#.utf8).write(to: folder.appendingPathComponent("\(index).json")) }
        store.read()
        #expect(store.cards.count == ScriptCard.maximumCards)
    }

    @Test func oldCardsAreStale() {
        let card = ScriptCard(id: "a", json: Data(#"{"title": "a"}"#.utf8), updated: Date(timeIntervalSinceNow: -601))!
        #expect(card.isStale(at: Date()) && !card.isRunning(at: Date()))
    }
}

@Suite("Arrange windows")
struct WindowSpotTests {
    let area = CGRect(x: -1501, y: 33, width: 1501, height: 875)

    @Test func neighboursMeetAndFillTheScreen() {
        for group: [WindowSpot] in [[.left, .right], [.leftThird, .middleThird, .rightThird]] {
            let frames = group.map { $0.frame(in: area) }
            for (one, next) in zip(frames, frames.dropFirst()) { #expect(one.maxX == next.minX) }
            #expect(frames.first?.minX == area.minX && frames.last?.maxX == area.maxX)
        }
        #expect(WindowSpot.top.frame(in: area).maxY == WindowSpot.bottom.frame(in: area).minY)
        #expect(WindowSpot.full.frame(in: area) == area)
        for spot in WindowSpot.allCases { #expect(area.contains(spot.frame(in: area)), "\(spot)") }
    }

    @Test func picksTheScreenWithMostOfTheWindow() {
        let screens = [CGRect(x: 0, y: 0, width: 1000, height: 800), CGRect(x: 1000, y: 0, width: 1000, height: 800)]
        #expect(WindowSpot.home(of: CGRect(x: 900, y: 0, width: 400, height: 300), in: screens) == 1)
        #expect(WindowSpot.home(of: .zero, in: []) == nil)
    }
}

@MainActor
@Suite("Crystal Clear in the notch")
struct CrystalClearModelTests {
    private func makeModel() -> IslandModel {
        let defaults = UserDefaults(suiteName: "NotchTests-\(UUID().uuidString)")!
        let model = IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil),
                                clipboard: ClipboardMonitor(pasteboard: NSPasteboard(name: NSPasteboard.Name("NotchTests-\(UUID().uuidString)"))),
                                notes: NotesStore(defaults: defaults),
                                cards: ScriptCards(folder: FileManager.default.temporaryDirectory.appendingPathComponent("none-\(UUID().uuidString)")))
        model.screen = .sample
        return model
    }

    @Test func captionsTakeTheClosedNotchAndOpenTheirPage() {
        let model = makeModel()
        model.startTimer(60)
        var words = Transcript()
        words.hear("Hello there.", isFinal: true)
        model.captions.pretend(words)
        #expect(model.presentation == .compact(primary: .captions, secondary: .timer))
        model.tapPill()
        #expect(model.presentation == .nook(.captions))
        model.captions.pretend(words, state: .off)
        model.collapse()
        #expect(model.presentation == .compact(primary: .timer, secondary: nil))
    }

    @Test func captionsGetTheirOwnRoom() {
        let engine = LayoutEngine(screen: .sample, appearance: .standard)
        let timer = engine.layout(for: .compact(primary: .timer, secondary: nil), home: HomeContent(), hovering: false).pill
        let captions = engine.layout(for: .compact(primary: .captions, secondary: nil), home: HomeContent(), hovering: false).pill
        #expect(captions.height > timer.height + 30 && captions.width > timer.width)
    }

    @Test func aRunningCardShowsAndFinishedOnesDoNot() {
        let model = makeModel()
        func card(_ extra: String) -> ScriptCard { ScriptCard(id: "a", json: Data("{\"title\": \"Build\"\(extra)}".utf8), updated: Date())! }
        model.cards.pretend([card(", \"progress\": 0.4")])
        #expect(model.presentation == .compact(primary: .card, secondary: nil))
        model.cards.pretend([card(", \"state\": \"done\"")])
        #expect(model.presentation == .hidden(peek: false), "nothing left to show")
    }

    @Test func askDoesWhatItSays() {
        let model = makeModel()
        model.notes.setText("First")
        model.run(.note("Second"))
        #expect(model.notes.text == "First\nSecond")
        #expect(model.ask.notice != nil)
        model.run(.timer(seconds: 90))
        #expect(model.timer.timer?.duration == 90)
        model.cancelTimer()
        model.showTab(.ask)
        #expect(model.presentation == .nook(.ask))
        model.run(.tool(.arrange))
        #expect(model.presentation == .nook(.arrange))
    }

    @Test func glassLetsMoreThroughThanItHides() {
        #expect(GlassSurface.smokeDepth(tint: 0, solid: false) < 0.3)
        #expect(GlassSurface.smokeDepth(tint: 0.5, solid: false) < 0.6)
        #expect(GlassSurface.smokeDepth(tint: 0.5, solid: true) > 0.9)
    }
}
