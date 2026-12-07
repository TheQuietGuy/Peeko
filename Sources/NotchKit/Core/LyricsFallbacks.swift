import Foundation

/// Where lyrics come from when LRCLIB has no timed ones: a file of your own, NetEase (opt-in),
/// or LRCLIB's plain lyrics with guessed timing. None of it listens to the song.
extension LyricsLookup {
    /// Plain lyrics spread over the song: each line gets time in proportion to its length, after
    /// a short intro and before a short outro, and a blank line (a verse break) is a pause.
    /// Marked `estimated`, so the view can say the timing is approximate.
    /// shortcut: real songs have long instrumental sections this can't know about, so lines can
    /// drift a little early or late mid-song. Good enough to sing along; offset buttons fix it.
    public static func estimated(plain: String, duration: TimeInterval) -> SyncedLyrics? {
        guard duration > 20 else { return nil }
        let texts = plain.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .drop { $0.isEmpty }
        let weights = texts.map { Double($0.isEmpty ? 12 : $0.count + 8) }
        let total = weights.reduce(0, +)
        guard total > 0 else { return nil }
        let start = min(duration * 0.08, 15), length = duration * 0.92 - start
        var time = start
        var lines: [SyncedLyrics.Line] = []
        for (text, weight) in zip(texts, weights) {
            lines.append(SyncedLyrics.Line(time: time, text: text))
            time += length * weight / total
        }
        var lyrics = SyncedLyrics(lines: lines)
        lyrics?.estimated = true
        return lyrics
    }

    /// Your own lyrics, from ~/Music/Lyrics: "Artist - Title.lrc" or "Title.lrc", or the same
    /// names as .txt for plain lyrics (timed like LRCLIB's plain ones).
    public static func localFile(for key: Key, in folder: URL, duration: TimeInterval?) -> SyncedLyrics? {
        func safe(_ name: String) -> String { name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") }
        let names = ["\(safe(key.artist)) - \(safe(key.title))", safe(key.title), safe(cleanTitle(key.title))]
        for name in names {
            if let lrc = try? String(contentsOf: folder.appendingPathComponent(name + ".lrc"), encoding: .utf8),
               let lyrics = SyncedLyrics(lrc: lrc) { return lyrics }
            if let plain = try? String(contentsOf: folder.appendingPathComponent(name + ".txt"), encoding: .utf8),
               let duration, let lyrics = estimated(plain: plain, duration: duration) { return lyrics }
        }
        return nil
    }

    public static let localFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/Lyrics", isDirectory: true)
}

/// NetEase Cloud Music's lyrics, through the unofficial endpoints its web player uses. No key or
/// sign-in; strong on Asian and global pop. Opt-in, because NetEase doesn't offer this publicly.
public enum NetEaseLookup {
    public static func searchURL(for key: LyricsLookup.Key) -> URL? {
        var components = URLComponents(string: "https://music.163.com/api/search/get")
        components?.queryItems = [
            URLQueryItem(name: "s", value: "\(key.title) \(key.artist)"),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "10"),
        ]
        return components?.url
    }

    public static func lyricURL(id: Int) -> URL? {
        URL(string: "https://music.163.com/api/song/lyric?id=\(id)&lv=1")
    }

    struct Search: Decodable {
        struct Result: Decodable { var songs: [Song]? }
        struct Song: Decodable {
            struct Artist: Decodable { var name: String }
            var id: Int
            var name: String
            /// Milliseconds.
            var duration: Double?
            var artists: [Artist]?
        }
        var result: Result?
    }

    /// The first hit with the same title, an overlapping artist and a length within 3 s.
    public static func songID(from data: Data, for key: LyricsLookup.Key) -> Int? {
        let clean = LyricsLookup.cleaned(key)
        return (try? JSONDecoder().decode(Search.self, from: data))?.result?.songs?.first { song in
            LyricsLookup.matches(LyricsLookup.Record(duration: song.duration.map { $0 / 1000 }, trackName: song.name,
                                                     artistName: song.artists?.map(\.name).joined(separator: ", ")), clean)
        }?.id
    }

    private struct Lyric: Decodable {
        struct LRC: Decodable { var lyric: String? }
        var lrc: LRC?
    }

    /// NetEase opens with credit lines ("作词 : …", "Producer : …"); they aren't sung. Any
    /// "Name : value" line before the first lyric goes, and Chinese credits wherever they are,
    /// so a sung line with a colon in it stays.
    public static func lyrics(from data: Data) -> SyncedLyrics? {
        guard let lrc = (try? JSONDecoder().decode(Lyric.self, from: data))?.lrc?.lyric,
              let parsed = SyncedLyrics(lrc: lrc) else { return nil }
        func matches(_ line: SyncedLyrics.Line, _ pattern: String) -> Bool { line.text.range(of: pattern, options: .regularExpression) != nil }
        let credit = #"^\s*[^:：]{1,24}\s?[:：]\s"#
        let chinese = #"^\s*(作词|作曲|编曲|制作人|混音|母带|和声|录音|监制|出品)[^:：]{0,8}[:：]"#
        return SyncedLyrics(lines: parsed.lines.drop { matches($0, credit) }.filter { !matches($0, chinese) })
    }
}
