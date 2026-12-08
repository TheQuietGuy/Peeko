import Foundation
import Testing
@testable import NotchKit

@MainActor
@Suite("Music sources (3.1)")
struct MusicSourcesTests {
    @Test func aSongCountsAfterHalfOrFourMinutes() throws {
        let short = try #require(ScrobbleTrack(NowPlayingInfo(title: "Song", artist: "Band", duration: 200)))
        #expect(short.listenedAfter == 100)
        let long = try #require(ScrobbleTrack(NowPlayingInfo(title: "Epic", artist: "Band", duration: 900)))
        #expect(long.listenedAfter == 240)
        #expect(ScrobbleTrack(NowPlayingInfo(title: "Jingle", artist: "Band", duration: 20)) == nil, "under 30 seconds")
        #expect(ScrobbleTrack(NowPlayingInfo(title: "Video", duration: 200)) == nil, "no artist")
    }

    @Test func listenBrainzGetsPlayingNowThenTheListen() throws {
        let track = try #require(ScrobbleTrack(NowPlayingInfo(title: "Song", artist: "Band", album: "LP", duration: 200)))
        let now = track.listenBrainzBody(listenedAt: nil)
        #expect(now["listen_type"] as? String == "playing_now")
        let listen = track.listenBrainzBody(listenedAt: Date(timeIntervalSince1970: 1000))
        #expect(listen["listen_type"] as? String == "single")
        let payload = try #require((listen["payload"] as? [[String: Any]])?.first)
        #expect(payload["listened_at"] as? Int == 1000)
        let metadata = try #require(payload["track_metadata"] as? [String: Any])
        #expect(metadata["artist_name"] as? String == "Band" && metadata["release_name"] as? String == "LP")
    }

    @Test func aListenIsSentOnceAfterHalfTheSongEvenAcrossAPause() async throws {
        let listenBrainz = ListenBrainz()
        listenBrainz.connected = true
        var sent: [String] = []
        listenBrainz.send = { sent.append($0["listen_type"] as? String ?? "") }
        let start = Date()
        // A 60 s song already 29.8 s in: the listen is due in 0.2 s.
        var info = NowPlayingInfo(title: "Song", artist: "Band", duration: 60, elapsed: 29.8, sampledAt: start, playbackRate: 1, isPlaying: true)
        listenBrainz.update(info, now: start)
        #expect(sent == ["playing_now"])
        info.isPlaying = false
        listenBrainz.update(info, now: start)
        try await Task.sleep(for: .milliseconds(400))
        #expect(sent == ["playing_now"], "paused: no listen yet")
        info.isPlaying = true
        info.sampledAt = Date()
        listenBrainz.update(info)
        listenBrainz.update(info)
        try await Task.sleep(for: .milliseconds(600))
        #expect(sent == ["playing_now", "single"], "sent once, and playing now isn't repeated")
    }

    @Test func theSleepTimerCanBeSetAndTurnedOff() {
        let service = NowPlayingService()
        service.sleep(after: 30)
        let sleepAt = service.sleepAt
        #expect(sleepAt.map { abs($0.timeIntervalSinceNow - 1800) < 5 } == true)
        service.sleep(after: nil)
        #expect(service.sleepAt == nil)
    }

    @Test func googleAccountsAreRecognised() {
        #expect(CalendarService.isGoogle("Google"))
        #expect(CalendarService.isGoogle("me@gmail.com"))
        #expect(!CalendarService.isGoogle("iCloud"))
        #expect(!CalendarService.isGoogle("On My Mac"))
    }

    @Test func theHeartOnlyFlipsWhenAsked() {
        #expect(MusicFavorite.script(toggle: true).contains("set favorited of t to not"))
        #expect(!MusicFavorite.script(toggle: false).contains("set favorited"))
        #expect(MusicFavorite.script(toggle: false).contains("is running"), "never launches Music")
    }
}
