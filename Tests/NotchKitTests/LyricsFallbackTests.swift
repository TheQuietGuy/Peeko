import Foundation
import Testing
@testable import NotchKit

@Suite("Lyrics fallbacks")
struct LyricsFallbackTests {
    let key = LyricsLookup.Key(title: "Blinding Lights", artist: "The Weeknd", duration: 200)

    @Test func plainLyricsAreSpreadOverTheSong() throws {
        let lyrics = try #require(LyricsLookup.estimated(plain: "\nFirst line\nSecond, longer line here\n\nAfter the break", duration: 200))
        #expect(lyrics.estimated)
        #expect(lyrics.lines.map(\.text) == ["First line", "Second, longer line here", "", "After the break"])
        #expect(lyrics.lines[0].time == 15)  // after the intro: 8 % of 200 s, capped at 15 s
        #expect(lyrics.lines.last!.time < 184)  // before the outro
        // A longer line is given longer.
        #expect(lyrics.lines[2].time - lyrics.lines[1].time > lyrics.lines[1].time - lyrics.lines[0].time)
        #expect(LyricsLookup.estimated(plain: "Too short", duration: 10) == nil)
    }

    @Test func ownFilesComeFirst() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(LyricsLookup.localFile(for: key, in: folder, duration: 200) == nil)
        try "I said, ooh".write(to: folder.appendingPathComponent("Blinding Lights.txt"), atomically: true, encoding: .utf8)
        #expect(LyricsLookup.localFile(for: key, in: folder, duration: 200)?.estimated == true)
        try "[00:12.00] I've been tryna call".write(to: folder.appendingPathComponent("The Weeknd - Blinding Lights.lrc"), atomically: true, encoding: .utf8)
        let own = try #require(LyricsLookup.localFile(for: key, in: folder, duration: 200))
        #expect(own.lines.first?.time == 12 && !own.estimated)
    }

    @Test func netEasePicksTheSameSongAndDropsCredits() throws {
        let search = Data("""
        {"result":{"songs":[
          {"id":1,"name":"Blinding Lights (Remix)","duration":200000,"artists":[{"name":"The Weeknd"}]},
          {"id":2,"name":"Blinding Lights","duration":260000,"artists":[{"name":"The Weeknd"}]},
          {"id":3,"name":"Blinding Lights","duration":200045,"artists":[{"name":"Someone Else"}]},
          {"id":4,"name":"Blinding Lights","duration":200045,"artists":[{"name":"The Weeknd"}]}
        ]}}
        """.utf8)
        #expect(NetEaseLookup.songID(from: search, for: key) == 4)
        let lyric = Data(#"{"lrc":{"lyric":"[00:00.000] 制作人 : Max Martin\n[00:01.000] 作词 : Abel Tesfaye\n[00:02.000] Producer : Oscar Holter\n[00:12.000] I've been tryna call\n[00:20.000] Note to self : call back"}}"#.utf8)
        #expect(try #require(NetEaseLookup.lyrics(from: lyric)).lines.map(\.text) == ["I've been tryna call", "Note to self : call back"])
    }

    @Test func instrumentalAndPlainRecordsAreRead() throws {
        let record = try JSONDecoder().decode(LyricsLookup.Record.self, from: Data(#"{"instrumental":false,"plainLyrics":"Hello","syncedLyrics":null,"duration":200}"#.utf8))
        #expect(record.plainLyrics == "Hello")
        #expect(LyricsLookup.lyrics(from: record, for: key) == nil)
    }
}

/// LRCLIB with only plain lyrics, or an instrumental, depending on the title asked for.
private final class PlainOnlyLRCLIB: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!.absoluteString
        let instrumental = url.contains("Interlude")
        let title = instrumental ? "Interlude" : "Quiet Song"
        let record = #"{"duration":200,"instrumental":\#(instrumental),"plainLyrics":"\#(instrumental ? "" : "One line\\nTwo lines")","syncedLyrics":null,"trackName":"\#(title)","artistName":"Band"}"#
        let body = url.contains("/api/search") ? "[\(record)]" : record
        let status = url.contains("music.163.com") ? 500 : 200
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor
@Suite("Lyrics chain")
struct LyricsChainTests {
    private func service() -> LyricsService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PlainOnlyLRCLIB.self]
        return LyricsService(session: URLSession(configuration: configuration))
    }

    /// Waits for the lookup instead of a fixed time, which lost the race on a busy machine.
    private func waitUntil(_ done: () -> Bool) async throws {
        for _ in 0..<50 where !done() { try await Task.sleep(for: .milliseconds(100)) }
    }

    @Test func plainLyricsAreShownWithGuessedTiming() async throws {
        let lyrics = service()
        lyrics.update(for: NowPlayingInfo(title: "Quiet Song", artist: "Band", duration: 200), enabled: true)
        try await waitUntil { lyrics.current != nil }
        #expect(lyrics.current?.estimated == true)
        #expect(lyrics.current?.lines.map(\.text) == ["One line", "Two lines"])
    }

    @Test func anInstrumentalStopsTheSearch() async throws {
        let lyrics = service()
        // NetEase would answer 500 (a failure, not remembered); an instrumental never asks it.
        lyrics.update(for: NowPlayingInfo(title: "Interlude", artist: "Band", duration: 200), enabled: true, netease: true)
        try await waitUntil { !lyrics.cache.isEmpty }
        #expect(lyrics.current == nil)
        #expect(lyrics.cache.values.contains { $0 == nil })
    }
}
