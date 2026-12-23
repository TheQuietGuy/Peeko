import AppKit
import Foundation
import Testing
@testable import NotchKit

private func isolatedDefaults() -> UserDefaults {
    let name = "NotchTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

@Suite("Pinned clips and search")
struct ClipboardPinTests {
    @Test func pinnedClipsStayOnTopAndSurviveClearing() throws {
        var history = ClipboardHistory()
        history.add("first")
        history.add("second")
        let first = try #require(history.entries.first { $0.text == "first" })
        let pinned = history.togglePin(first.id)
        #expect(pinned)
        history.add("third")
        #expect(history.entries.map(\.text) == ["first", "third", "second"])
        // Copying a pinned clip again doesn't move it or repeat it.
        history.add("first")
        #expect(history.entries.map(\.text) == ["first", "third", "second"])
        history.removeAll()
        #expect(history.entries.map(\.text) == ["first"])
    }

    @Test func pinnedClipsDontCountTowardsTheHistory() throws {
        var history = ClipboardHistory()
        history.add("kept")
        try history.togglePin(#require(history.entries.first?.id))
        for index in 0..<(ClipboardHistory.capacity + 3) { history.add("item \(index)") }
        #expect(history.entries.first?.text == "kept")
        #expect(history.entries.count == ClipboardHistory.capacity + 1)
    }

    @Test func pinsAreLimited() {
        var history = ClipboardHistory()
        for index in 0..<(ClipboardHistory.pinnedCapacity + 1) { history.add("pin \(index)") }
        for entry in history.entries { history.togglePin(entry.id) }
        #expect(history.pinnedCount == ClipboardHistory.pinnedCapacity)
        #expect(!history.canPin)
    }

    @Test func searchMatchesEveryWordIgnoringCase() {
        var history = ClipboardHistory()
        history.add("Meeting link for Friday", appName: "Mail")
        history.add("git push origin main", appName: "Terminal")
        #expect(history.matching("FRIDAY meeting").map(\.text) == ["Meeting link for Friday"])
        #expect(history.matching("terminal").map(\.text) == ["git push origin main"])
        #expect(history.matching("  ").count == 2)
        #expect(history.matching("nothing").isEmpty)
    }

    @MainActor @Test func onlyPinnedClipsAreSaved() throws {
        let defaults = isolatedDefaults()
        let pasteboard = NSPasteboard.withUniqueName()
        let monitor = ClipboardMonitor(pasteboard: pasteboard, defaults: defaults)
        pasteboard.clearContents()
        pasteboard.setString("keep me", forType: .string)
        monitor.check()
        pasteboard.clearContents()
        pasteboard.setString("forget me", forType: .string)
        monitor.check()
        try monitor.togglePin(#require(monitor.history.entries.first { $0.text == "keep me" }?.id))
        let reopened = ClipboardMonitor(pasteboard: pasteboard, defaults: defaults)
        #expect(reopened.history.entries.map(\.text) == ["keep me"])
        #expect(reopened.history.entries.first?.isPinned == true)
    }
}

@MainActor
@Suite("Pinned tray items")
struct TrayPinTests {
    @Test func pinnedFilesComeBackAfterARestart() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let pinned = folder.appendingPathComponent("pinned.txt")
        let loose = folder.appendingPathComponent("loose.txt")
        try Data().write(to: pinned)
        try Data().write(to: loose)
        let defaults = isolatedDefaults()

        let tray = TrayStore(folder: folder, defaults: defaults)
        tray.add([pinned, loose])
        try tray.togglePin(#require(tray.items.first { $0.name == "pinned.txt" }?.id))
        #expect(tray.ordered.map(\.name) == ["pinned.txt", "loose.txt"])
        tray.removeAll()
        #expect(tray.items.map(\.name) == ["pinned.txt"])
        tray.endSession()

        // A pinned file that's renamed is still found.
        let renamed = folder.appendingPathComponent("renamed.txt")
        try FileManager.default.moveItem(at: pinned, to: renamed)
        let reopened = TrayStore(folder: folder, defaults: defaults)
        #expect(reopened.items.map(\.name) == ["renamed.txt"])
        #expect(reopened.items.first?.isPinned == true)
    }

    @Test func aPinnedFileRenamedWhilePeekoRunsIsFollowed() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("a.txt"), other = folder.appendingPathComponent("b.txt")
        try Data("a".utf8).write(to: file)
        try Data("b".utf8).write(to: other)
        let tray = TrayStore(folder: folder, defaults: isolatedDefaults())
        tray.add([file, other])
        try tray.togglePin(#require(tray.items.first { $0.name == "a.txt" }?.id))
        try FileManager.default.moveItem(at: file, to: folder.appendingPathComponent("a2.txt"))
        try FileManager.default.moveItem(at: other, to: folder.appendingPathComponent("b2.txt"))
        tray.pruneMissing()
        #expect(tray.items.map(\.name) == ["a2.txt"], "the pinned one is followed, the loose one goes")
        #expect(tray.items.first?.isPinned == true)
    }

    @Test func aPinnedFileThatsGoneIsDropped() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("gone.txt")
        try Data().write(to: file)
        let defaults = isolatedDefaults()
        let tray = TrayStore(folder: folder, defaults: defaults)
        tray.add([file])
        try tray.togglePin(#require(tray.items.first?.id))
        try FileManager.default.removeItem(at: file)
        #expect(TrayStore(folder: folder, defaults: defaults).items.isEmpty)
    }
}

@Suite("Lyrics")
struct LyricsTests {
    @Test func parsesTimedLines() throws {
        let lyrics = try #require(SyncedLyrics(lrc: """
        [ar:Someone]
        [ti:Song]
        [00:01.50] First line
        [00:04.00][00:20.25] Chorus
        [00:08.10]
        [00:10.00] Second line
        """))
        #expect(lyrics.lines.map(\.text) == ["First line", "Chorus", "", "Second line", "Chorus"])
        #expect(lyrics.lines.map(\.time) == [1.5, 4, 8.1, 10, 20.25])
    }

    @Test func findsTheLineBeingSung() throws {
        let lyrics = try #require(SyncedLyrics(lrc: "[00:01.00] a\n[00:05.00] b\n[00:09.00] c"))
        #expect(lyrics.index(at: 0.5) == nil)
        #expect(lyrics.index(at: 1) == 0)
        #expect(lyrics.index(at: 7) == 1)
        #expect(lyrics.index(at: 300) == 2)
    }

    @Test func readsWordStampsAndOffsets() throws {
        let lyrics = try #require(SyncedLyrics(lrc: """
        [ti:Song]
        [offset:+500]
        [00:10.00]<00:10.00>Neon <00:10.50>on the <00:11.20>window\r
        [00:14.00] plain line
        """))
        // The offset moves lines half a second earlier; word stamps don't show as text.
        #expect(lyrics.lines.map(\.text) == ["Neon on the window", "plain line"])
        #expect(lyrics.lines.map(\.time) == [9.5, 13.5])
        // Sung until just after the last stamped word, not until the next line.
        let sung = lyrics.singing(of: 0)
        #expect(sung > 1.2 && sung < 2.6)
        // A plain line's singing time is a guess that never runs into the next line.
        #expect(lyrics.singing(of: 1) <= lyrics.duration(of: 1))
    }

    @Test func badStampsFromTheInternetAreIgnored() {
        // "nan" and "inf" read as numbers in Swift; they used to reach a sleep and crash.
        #expect(SyncedLyrics(lrc: "[00:10.00]a\n[nan:00.00]b\n[inf:00.00]c\n[00:nan]d")?.lines.count == 1)
        #expect(SyncedLyrics(lrc: "[offset:nan]\n[00:10.00]a")?.lines.first?.time == 10)
        // A comma before the hundredths is common in files from Windows tools.
        #expect(SyncedLyrics(lrc: "[00:10,50]a")?.lines.first?.time == 10.5)
        // Lines from any source with a bad time are dropped.
        #expect(SyncedLyrics(lines: [.init(time: .nan, text: "a"), .init(time: 2, text: "b")])?.lines.count == 1)
    }

    @Test func romanisesOnlyWhatItCanDoWell() {
        #expect(Romanization.latin("사랑해") == "salanghae")
        #expect(Romanization.latin("我爱你") == "wo ai ni")
        #expect(Romanization.latin("さくら") == "sakura")
        #expect(Romanization.latin("Hello there") == nil)
        // Japanese with kanji would come out as Chinese readings: left alone.
        #expect(Romanization.latin("桜が咲く") == nil)
        // In a Japanese song, a line of kanji alone is left too.
        #expect(Romanization.lines(["さくら", "運命"]) == ["sakura", nil])
        #expect(Romanization.lines(["我爱你"]) == ["wo ai ni"])
    }

    @Test func arabicComesOutSingable() {
        // The system transform gives "hbyby ya nwr alʿyn"; vowels are guessed where a word needs one.
        #expect(Romanization.latin("حبيبي يا نور العين") == "habibi ya nour al-'in")
        #expect(Romanization.latin("أنا قلبي") == "ana qalbi")
        // Vowel marks, when a line has them, are read instead of guessed.
        #expect(Romanization.latin("حَبِيبِي") == "habiibii")
        #expect(Romanization.latin("وَطَن، يا") == "watan, ya")
    }

    @Test func spanishFrenchItalianAndArabicAreOfferedForTranslation() throws {
        let songs = [
            "es": "Despacito, quiero respirar tu cuello despacito\nDeja que te diga cosas al oído",
            "fr": "Non, je ne regrette rien\nNi le bien qu'on m'a fait, ni le mal",
            "it": "Nel blu dipinto di blu\nFelice di stare lassù",
            "ar": "حبيبي يا نور العين\nيا ساكن خيالي",
        ]
        for (code, text) in songs {
            let lrc = text.split(separator: "\n").enumerated().map { "[00:\(10 + $0.offset * 4).00]\($0.element)" }.joined(separator: "\n")
            let lyrics = try #require(SyncedLyrics(lrc: lrc))
            #expect(LyricsLanguage.detect(lyrics) == code)
            #expect(LyricsLanguage.needsTranslation(code, for: "en-GB"))
        }
    }

    @Test func plainLyricsArentTimed() {
        #expect(SyncedLyrics(lrc: "Just words\nwith no times") == nil)
        #expect(SyncedLyrics(lrc: "[ar:Someone]\n[00:01.00]") == nil)
    }

    @Test func aRecordOfADifferentLengthIsntUsed() throws {
        let key = try #require(LyricsLookup.Key(NowPlayingInfo(title: "Song", artist: "Band", duration: 200)))
        let close = LyricsLookup.Record(duration: 201, instrumental: false, syncedLyrics: "[00:01.00] hi")
        let far = LyricsLookup.Record(duration: 260, instrumental: false, syncedLyrics: "[00:01.00] hi")
        let instrumental = LyricsLookup.Record(duration: 200, instrumental: true, syncedLyrics: nil)
        #expect(LyricsLookup.lyrics(from: close, for: key) != nil)
        #expect(LyricsLookup.lyrics(from: far, for: key) == nil)
        #expect(LyricsLookup.lyrics(from: instrumental, for: key) == nil)
    }

    @Test func noLookupWithoutAnArtist() {
        #expect(LyricsLookup.Key(NowPlayingInfo(title: "Some video")) == nil)
    }

    @Test func cleansTheExtrasPlayersAddToNames() {
        func clean(_ title: String, _ artist: String) -> String {
            let key = LyricsLookup.cleaned(LyricsLookup.Key(title: title, artist: artist))
            return "\(key.title) | \(key.artist)"
        }
        #expect(clean("Blinding Lights", "The Weeknd") == "Blinding Lights | The Weeknd")
        #expect(clean("Stay (feat. Justin Bieber)", "The Kid LAROI, Justin Bieber") == "Stay | The Kid LAROI")
        #expect(clean("Here Comes the Sun - Remastered 2009", "The Beatles") == "Here Comes the Sun | The Beatles")
        #expect(clean("Daft Punk - One More Time [Official Video]", "Daft Punk - Topic") == "One More Time | Daft Punk")
        #expect(clean("Song ft. Someone", "ArtistVEVO") == "Song | Artist")
        #expect(clean("Live Forever", "Oasis") == "Live Forever | Oasis")
    }

    @Test func aLooseSearchKeepsOnlyTheSameSong() throws {
        let key = LyricsLookup.Key(title: "Stay (feat. Justin Bieber)", artist: "The Kid LAROI")
        let same = LyricsLookup.Record(duration: nil, instrumental: false, syncedLyrics: "[00:01.00] hi", trackName: "STAY")
        let other = LyricsLookup.Record(duration: nil, instrumental: false, syncedLyrics: "[00:01.00] hi", trackName: "Without You")
        let otherBand = LyricsLookup.Record(duration: nil, instrumental: false, syncedLyrics: "[00:01.00] hi", trackName: "Stay", artistName: "Rihanna")
        let sameBand = LyricsLookup.Record(duration: nil, instrumental: false, syncedLyrics: "[00:01.00] hi", trackName: "Stay", artistName: "The Kid LAROI & Justin Bieber")
        #expect(LyricsLookup.lyrics(from: same, for: key) != nil)
        #expect(LyricsLookup.lyrics(from: other, for: key) == nil)
        #expect(LyricsLookup.lyrics(from: otherBand, for: key) == nil)
        #expect(LyricsLookup.lyrics(from: sameBand, for: key) != nil)
        #expect(LyricsLookup.sameTitle("Don’t Stop Me Now", "Dont Stop Me Now - Remastered 2011"))
        // A remix isn't the original, either way round.
        let remix = LyricsLookup.Record(duration: nil, instrumental: false, syncedLyrics: "[00:01.00] hi", trackName: "Ocean Eyes (Blackbear Remix)", artistName: "Billie Eilish & blackbear")
        #expect(LyricsLookup.lyrics(from: remix, for: LyricsLookup.Key(title: "Ocean Eyes", artist: "Billie Eilish")) == nil)
        let video = LyricsLookup.Record(duration: nil, instrumental: false, syncedLyrics: "[00:01.00] hi", trackName: "Daft Punk - One More Time", artistName: "Daft Punk")
        #expect(LyricsLookup.lyrics(from: video, for: LyricsLookup.Key(title: "One More Time [Official Video]", artist: "Daft Punk - Topic")) != nil)
    }

    @Test func readsSpotifysTimedLyrics() throws {
        let json = #"{"lyrics":{"syncType":"LINE_SYNCED","lines":[{"startTimeMs":"960","words":"One, two","endTimeMs":"0"},{"startTimeMs":"4020","words":"♪","endTimeMs":"0"},{"startTimeMs":"8000","words":"Three","endTimeMs":"0"}]},"colors":{}}"#
        let lyrics = try #require(SpotifyLookup.lyrics(from: Data(json.utf8)))
        #expect(lyrics.lines.map(\.text) == ["One, two", "", "Three"])
        #expect(lyrics.lines.map(\.time) == [0.96, 4.02, 8])
        let unsynced = #"{"lyrics":{"syncType":"UNSYNCED","lines":[{"startTimeMs":"0","words":"a"}]}}"#
        #expect(SpotifyLookup.lyrics(from: Data(unsynced.utf8)) == nil)
        #expect(SpotifyLookup.lyrics(from: Data("not json".utf8)) == nil)
    }

    @Test func readsOnlyTrackIDsFromSpotify() {
        #expect(SpotifyLookup.trackID(fromURI: "spotify:track:5f8eCNwTlr0RJopE9vQ6mB") == "5f8eCNwTlr0RJopE9vQ6mB")
        #expect(SpotifyLookup.trackID(fromURI: "spotify:episode:5f8eCNwTlr0RJopE9vQ6mB") == nil)
        #expect(SpotifyLookup.trackID(fromURI: "spotify:track:../../x") == nil)
    }

    @Test func requestsAskForTheExactSong() throws {
        let key = try #require(LyricsLookup.Key(NowPlayingInfo(title: "Hey Jude", artist: "The Beatles", album: "1", duration: 431.2)))
        let url = try #require(LyricsLookup.getURL(for: key)).absoluteString
        #expect(url.hasPrefix("https://lrclib.net/api/get?"))
        #expect(url.contains("track_name=Hey%20Jude"))
        #expect(url.contains("duration=431"))
    }
}

@MainActor
@Suite("Lyrics per song")
struct LyricsPerSongTests {
    @Test func nudgesAndHidesForThisSongOnly() async throws {
        let defaults = UserDefaults(suiteName: "lyrics-\(UUID().uuidString)")!
        let model = IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil), notes: NotesStore(defaults: defaults))
        let song = NowPlayingInfo(title: "Neon Window", artist: "Juno Vale", duration: 194, elapsed: 10, sampledAt: Date(),
                                  playbackRate: 1, isPlaying: true, bundleIdentifier: "com.spotify.client")
        if let key = LyricsLookup.Key(song) { model.lyrics.cache[key] = .some(SyncedLyrics(lrc: "[00:01.00] hi")!) }
        model.nowPlaying.apply(song, artworkData: nil, accent: nil, settled: true)
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.showsLyrics)

        model.nudgeLyrics(by: 0.25)
        model.nudgeLyrics(by: 0.25)
        #expect(model.lyricsOffset == 0.5)
        model.nudgeLyrics(by: -0.5)
        #expect(model.settings.lyricsOffsets.isEmpty, "back to zero forgets the song")

        model.showsLyricsPage = true
        model.hideLyricsForSong()
        #expect(!model.showsLyrics)
        #expect(!model.showsLyricsPage)
    }
}

@Suite("Lyrics language")
struct LyricsLanguageTests {
    @Test func offersTranslationOnlyForOtherLanguages() throws {
        let korean = try #require(SyncedLyrics(lrc: "[00:01.00] 너를 사랑해 오늘 밤에\n[00:04.00] 우리 함께 춤을 춰요"))
        let english = try #require(SyncedLyrics(lrc: "[00:01.00] I will love you tonight\n[00:04.00] we dance together until the morning"))
        #expect(LyricsLanguage.detect(korean) == "ko")
        #expect(LyricsLanguage.needsTranslation("ko", for: "en-GB"))
        #expect(!LyricsLanguage.needsTranslation("en", for: "en-GB"))
        #expect(LyricsLanguage.detect(english) == "en")
    }
}


/// Answers every request after a delay, with lyrics for whatever was asked.
private final class SlowLyrics: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.6) { [self] in
            let body = #"{"duration":200,"instrumental":false,"syncedLyrics":"[00:01.00] late answer","trackName":"Song A","artistName":"Band"}"#
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

@MainActor
@Suite("Lyrics lookup")
struct LyricsLookupRaceTests {
    @Test func aLateAnswerForTheLastSongIsDropped() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SlowLyrics.self]
        let service = LyricsService(session: URLSession(configuration: configuration))
        let a = NowPlayingInfo(title: "Song A", artist: "Band", duration: 200)
        let b = NowPlayingInfo(title: "Song B", artist: "Band", duration: 200)
        if let key = LyricsLookup.Key(b) { service.cache[key] = .some(nil) }  // B has no lyrics
        service.update(for: a, enabled: true)
        try await Task.sleep(for: .milliseconds(700))  // A's lookup is under way
        service.update(for: b, enabled: true)
        try await Task.sleep(for: .seconds(1.5))       // A's answer arrives, too late
        #expect(service.current == nil)
        // Back on A, its lyrics are looked up again and shown.
        service.update(for: a, enabled: true)
        try await Task.sleep(for: .seconds(1.5))
        #expect(service.current?.lines.first?.text == "late answer")
    }
}
