import Foundation
import Observation

/// Finds timed lyrics for the song that's playing, from LRCLIB. Only the song's title, artist,
/// album and length are sent; nothing about you. Each song is looked up once per launch, and a
/// song without timed lyrics simply shows none.
@MainActor
@Observable
public final class LyricsService {
    /// Lyrics for the song now playing, or nil when there are none (or none yet).
    public private(set) var current: SyncedLyrics?

    @ObservationIgnored private var currentKey: LyricsLookup.Key?
    /// Answers so far, including "none" (nil), so a song isn't asked about twice.
    @ObservationIgnored var cache: [LyricsLookup.Key: SyncedLyrics?] = [:]
    @ObservationIgnored private var cacheOrder: [LyricsLookup.Key] = []
    @ObservationIgnored private var lookup: Task<Void, Never>?
    @ObservationIgnored private let session: URLSession

    private static let cacheLimit = 100

    public init(session: URLSession = LyricsService.waitingSession) {
        self.session = session
    }

    /// Waits for the network instead of failing at once, so a song that starts as Wi-Fi comes
    /// back after sleep still gets its lyrics.
    public static let waitingSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForResource = 30
        return URLSession(configuration: configuration)
    }()

    /// Call when the song changes. Pass nil (or switch lyrics off) to clear. With `spotify`, a
    /// song playing in Spotify that LRCLIB doesn't have is looked up on Spotify too; with
    /// `netease`, on NetEase Cloud Music.
    public func update(for info: NowPlayingInfo?, enabled: Bool, spotify: Bool = false, netease: Bool = false) {
        var key = enabled ? info.flatMap(LyricsLookup.Key.init) : nil
        key?.spotify = spotify && info?.bundleIdentifier == "com.spotify.client"
        key?.netease = netease
        guard key != currentKey else { return }
        currentKey = key
        lookup?.cancel()
        lookup = nil
        guard let key else {
            current = nil
            return
        }
        // Your own file wins, even over an earlier answer: you may have just added it.
        if let own = LyricsLookup.localFile(for: key, in: LyricsLookup.localFolder, duration: key.duration.map(Double.init)) {
            current = own
            return
        }
        if let cached = cache[key] {
            current = cached
            return
        }
        current = nil
        lookup = Task { [weak self, session] in
            // A short wait, so skipping through songs doesn't send a request for each one.
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            let found = await Self.find(key, session: session)
            guard !Task.isCancelled, let self else { return }
            // A failed request (offline) isn't remembered, so it's tried again next time.
            if case .some(let lyrics) = found { self.remember(lyrics, for: key) }
            if self.currentKey == key { self.current = found ?? nil }
        }
    }

    private func remember(_ lyrics: SyncedLyrics?, for key: LyricsLookup.Key) {
        cache[key] = .some(lyrics)
        cacheOrder.append(key)
        if cacheOrder.count > Self.cacheLimit {
            cache[cacheOrder.removeFirst()] = nil
        }
    }

    /// Every source after your own file: LRCLIB's timed lyrics, Spotify and NetEase when
    /// they're on, then LRCLIB's plain lyrics with guessed timing. A song LRCLIB marks as
    /// instrumental stops there. Nil when a lookup failed (offline), so it's tried again.
    nonisolated private static func find(_ key: LyricsLookup.Key, session: URLSession) async -> SyncedLyrics?? {
        let duration = key.duration.map(Double.init)
        guard let lrclib = await fetch(key, session: session) else { return nil }
        if let synced = lrclib.synced { return .some(synced) }
        if lrclib.instrumental { return .some(nil) }
        if key.spotify {
            guard let spotify = await SpotifyLyrics.shared.lyrics(for: key) else { return nil }
            if let spotify { return .some(spotify) }
        }
        if key.netease {
            guard let netease = await NetEaseLyrics.lyrics(for: key, session: session) else { return nil }
            if let netease { return .some(netease) }
        }
        return .some(lrclib.plain.flatMap { plain in duration.flatMap { LyricsLookup.estimated(plain: plain, duration: $0) } })
    }

    private struct LRCLIBAnswer {
        var synced: SyncedLyrics?
        var plain: String?
        var instrumental = false
    }

    /// Nil when the lookup failed. Notes the first matching plain lyrics and whether the song is
    /// instrumental on the way.
    nonisolated private static func fetch(_ key: LyricsLookup.Key, session: URLSession) async -> LRCLIBAnswer? {
        var answer = LRCLIBAnswer()
        func note(_ record: LyricsLookup.Record) {
            guard LyricsLookup.matches(record, key) else { return }
            if record.instrumental == true { answer.instrumental = true }
            if answer.plain == nil, let plain = record.plainLyrics, !plain.isEmpty { answer.plain = plain }
        }
        // The exact match first.
        if let url = LyricsLookup.getURL(for: key) {
            switch await request(url, as: LyricsLookup.Record.self, session: session) {
            case .found(let record):
                if let lyrics = LyricsLookup.lyrics(from: record, for: key) { return LRCLIBAnswer(synced: lyrics) }
                note(record)
                if answer.instrumental { return answer }
            case .notFound:
                break
            case .failed:
                return nil
            }
        }
        // Then looser searches: as given, without the extras players add, then free text.
        let clean = LyricsLookup.cleaned(key)
        var searches = [LyricsLookup.searchURL(for: key)]
        if clean != key { searches.append(LyricsLookup.searchURL(for: clean)) }
        searches.append(LyricsLookup.queryURL(for: clean))
        for url in searches.compactMap({ $0 }) {
            switch await request(url, as: [LyricsLookup.Record].self, session: session) {
            case .found(let records):
                if let lyrics = records.lazy.compactMap({ LyricsLookup.lyrics(from: $0, for: key) }).first { return LRCLIBAnswer(synced: lyrics) }
                records.forEach(note)
            case .notFound:
                continue
            case .failed:
                return nil
            }
        }
        return answer
    }

    enum Response<Value> {
        case found(Value)
        case notFound
        case failed
    }

    nonisolated static func request<Value: Decodable>(_ url: URL, as type: Value.Type, session: URLSession) async -> Response<Value> {
        var request = URLRequest(url: url, timeoutInterval: 10)
        // LRCLIB asks apps to say who they are.
        request.setValue("Peeko (https://github.com/TheQuietGuy/Peeko)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode else { return .failed }
        if status == 404 { return .notFound }
        guard status == 200, let value = try? JSONDecoder().decode(Value.self, from: data) else { return .failed }
        return .found(value)
    }
}

/// NetEase Cloud Music: search for the song, then fetch its lyrics.
enum NetEaseLyrics {
    /// The outer optional is nil when a request failed; the inner one when NetEase has none.
    static func lyrics(for key: LyricsLookup.Key, session: URLSession) async -> SyncedLyrics?? {
        guard let search = NetEaseLookup.searchURL(for: LyricsLookup.cleaned(key)) else { return .some(nil) }
        guard let (data, _) = try? await session.data(from: search) else { return nil }
        guard let id = NetEaseLookup.songID(from: data, for: key), let url = NetEaseLookup.lyricURL(id: id) else { return .some(nil) }
        guard let (lyric, _) = try? await session.data(from: url) else { return nil }
        return .some(NetEaseLookup.lyrics(from: lyric))
    }
}
