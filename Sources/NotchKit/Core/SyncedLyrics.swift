import Foundation

/// Lyrics timed to the song, line by line, from an LRC file ("[01:23.45] words"). Enhanced LRC
/// word stamps ("<01:23.80>word") are read for when a line's singing ends, and an [offset:ms]
/// tag moves every line.
public struct SyncedLyrics: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public var time: TimeInterval
        /// Empty for an instrumental gap.
        public var text: String
        /// When the last word ends, if the file says (enhanced LRC).
        public var end: TimeInterval?

        public init(time: TimeInterval, text: String, end: TimeInterval? = nil) {
            self.time = time
            self.text = text
            self.end = end
        }
    }

    public let lines: [Line]
    /// The times are guessed from plain lyrics, spread over the song, not sung-along timing.
    public var estimated = false

    /// Nil when there's nothing timed in it (plain lyrics, or only tags like [ar:Artist]).
    public init?(lrc: String) {
        var lines: [Line] = []
        var offset: TimeInterval = 0
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw).trimmingCharacters(in: .whitespaces)[...]
            // [offset:+500] moves every line 0.5 s earlier.
            if rest.lowercased().hasPrefix("[offset:"), let close = rest.firstIndex(of: "]"),
               let ms = Double(rest[rest.index(rest.startIndex, offsetBy: 8)..<close].trimmingCharacters(in: .whitespaces)),
               ms.isFinite {
                offset = ms / 1000
                continue
            }
            var times: [TimeInterval] = []
            // A line can carry several stamps when it repeats: [00:12.00][01:15.00] words
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let stamp = rest[rest.index(after: rest.startIndex)..<close]
                guard let time = Self.seconds(stamp) else { break }
                times.append(time)
                rest = rest[rest.index(after: close)...]
            }
            guard !times.isEmpty else { continue }
            let (text, wordTimes) = Self.words(in: rest)
            lines += times.map { start in
                // Word stamps belong to the line's first stamp; a repeat keeps their spacing from
                // its own start. Measured from the line's stamp, since the first word can come later.
                let end = wordTimes.last.map { start + ($0 - times[0]) + Self.lastWord(text) }
                return Line(time: start, text: text, end: end)
            }
        }
        if offset != 0 {
            lines = lines.map { Line(time: max(0, $0.time - offset), text: $0.text, end: $0.end.map { max(0, $0 - offset) }) }
        }
        self.init(lines: lines)
    }

    /// The text without word stamps, and the stamps' times.
    private static func words(in line: Substring) -> (String, [TimeInterval]) {
        guard line.contains("<") else { return (line.trimmingCharacters(in: .whitespaces), []) }
        var text = "", times: [TimeInterval] = []
        var rest = line
        while let open = rest.firstIndex(of: "<") {
            text += rest[..<open]
            guard let close = rest[open...].firstIndex(of: ">") else { break }
            if let time = seconds(rest[rest.index(after: open)..<close]) { times.append(time) }
            rest = rest[rest.index(after: close)...]
        }
        text += rest
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return (collapsed, times)
    }

    /// A rough time for the last word, whose end isn't stamped.
    private static func lastWord(_ text: String) -> TimeInterval {
        min(1.2, Double(text.split(separator: " ").last?.count ?? 0) * 0.09 + 0.25)
    }

    /// Nil when no line has words.
    init?(lines: [Line]) {
        // Any source can send a bad time ("NaN"); it would end up in a sleep and crash.
        let lines = lines.filter { $0.time.isFinite && $0.time >= 0 && $0.end.map(\.isFinite) != false }
        guard lines.contains(where: { !$0.text.isEmpty }) else { return nil }
        self.lines = lines.sorted { $0.time < $1.time }
    }

    /// How long the words of a line take to sing, for the sweep across it: the word stamps if
    /// the file has them, otherwise a guess from its length, never past the next line.
    public func singing(of index: Int) -> TimeInterval {
        guard lines.indices.contains(index) else { return 0 }
        let line = lines[index], until = duration(of: index)
        if let end = line.end, end > line.time { return min(end - line.time, until) }
        return min(until * 0.92, max(1.2, Double(line.text.count) * 0.075))
    }

    /// How long a line is sung for: until the next one starts, or 4 s for the last.
    public func duration(of index: Int) -> TimeInterval {
        guard lines.indices.contains(index) else { return 0 }
        return index + 1 < lines.count ? lines[index + 1].time - lines[index].time : 4
    }

    /// When each line still to come starts on the clock, for a song at `elapsed` seconds now.
    /// Lyrics redraw only at these moments instead of polling.
    public func upcomingStarts(after elapsed: TimeInterval, rate: Double, now: Date) -> [Date] {
        let rate = rate > 0 ? rate : 1
        return lines.filter { $0.time > elapsed }.map { now.addingTimeInterval(($0.time - elapsed) / rate) }
    }

    /// The line being sung at `elapsed`, or nil before the first one.
    public func index(at elapsed: TimeInterval) -> Int? {
        // The last line whose time has come; lines are sorted, so search from the end.
        var low = 0, high = lines.count - 1, found: Int?
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].time <= elapsed {
                found = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return found
    }

    /// "mm:ss", "mm:ss.xx", "mm:ss:xx" or "mm:ss,xx". Tags like "ar:Artist" aren't times, and
    /// neither is anything that reads as "nan" or "inf": files come from anyone on the internet.
    private static func seconds(_ stamp: Substring) -> TimeInterval? {
        let parts = stamp.split(separator: ":", maxSplits: 1)
        guard parts.count == 2, let minutes = Int(parts[0].trimmingCharacters(in: .whitespaces)), minutes >= 0 else { return nil }
        let secondsPart = parts[1].replacingOccurrences(of: ":", with: ".").replacingOccurrences(of: ",", with: ".")
        guard let seconds = Double(secondsPart), seconds.isFinite, seconds >= 0, seconds < 60 else { return nil }
        return Double(minutes) * 60 + seconds
    }
}

/// Matching a playing track to lyrics from LRCLIB (lrclib.net), a free, open lyrics database.
public enum LyricsLookup {
    /// What identifies a track: lyrics are looked up once per key.
    public struct Key: Hashable, Sendable {
        public var title: String
        public var artist: String
        public var album: String
        /// Rounded to whole seconds; nil when the player doesn't say.
        public var duration: Int?
        /// Spotify's own lyrics may be tried when LRCLIB has none.
        public var spotify = false
        /// NetEase Cloud Music may be tried when LRCLIB and Spotify have none.
        public var netease = false

        public init(title: String, artist: String, album: String = "", duration: Int? = nil) {
            self.title = title
            self.artist = artist
            self.album = album
            self.duration = duration
        }

        public init?(_ info: NowPlayingInfo) {
            let title = info.title.trimmingCharacters(in: .whitespaces)
            let artist = info.artist.trimmingCharacters(in: .whitespaces)
            // Without an artist (most web videos) a match would be a guess.
            guard !title.isEmpty, !artist.isEmpty else { return nil }
            self.title = title
            self.artist = artist
            album = info.album.trimmingCharacters(in: .whitespaces)
            duration = info.duration.map { Int($0.rounded()) }
        }
    }

    public static func getURL(for key: Key) -> URL? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: key.title),
            URLQueryItem(name: "artist_name", value: key.artist),
        ]
        if !key.album.isEmpty { items.append(URLQueryItem(name: "album_name", value: key.album)) }
        if let duration = key.duration { items.append(URLQueryItem(name: "duration", value: String(duration))) }
        components?.queryItems = items
        return components?.url
    }

    public static func searchURL(for key: Key) -> URL? {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: key.title),
            URLQueryItem(name: "artist_name", value: key.artist),
        ]
        return components?.url
    }

    /// Free-text search, the last try for titles that don't match any other way.
    public static func queryURL(for key: Key) -> URL? {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [URLQueryItem(name: "q", value: "\(key.title) \(key.artist)")]
        return components?.url
    }

    /// The same song without the extras players add to names: "(feat. X)", "- 2011 Remaster",
    /// "[Official Video]", "Artist - Topic", "Artist - Song" from video sites.
    public static func cleaned(_ key: Key) -> Key {
        var artist = key.artist
        for suffix in [" - Topic", "VEVO", " Official"] where artist.hasSuffix(suffix) {
            artist = String(artist.dropLast(suffix.count))
        }
        // The first of several artists: "A, B", "A feat. B", "A x B".
        if let split = artist.range(of: #"\s*(,|;| feat\.?| ft\.| featuring| x )\s*"#, options: [.regularExpression, .caseInsensitive]) {
            artist = String(artist[..<split.lowerBound])
        }
        var title = cleanTitle(key.title)
        if let dash = title.range(of: " - "), title[..<dash.lowerBound].caseInsensitiveCompare(artist) == .orderedSame {
            title = String(title[dash.upperBound...])
        }
        var clean = Key(title: title, artist: artist.trimmingCharacters(in: .whitespaces), album: key.album, duration: key.duration)
        clean.spotify = key.spotify
        clean.netease = key.netease
        return clean
    }

    /// Whether two names (titles or artists) overlap, ignoring case, accents, punctuation and
    /// extras: "Don’t Stop Me Now" and "Dont Stop Me Now (Remastered)" match.
    public static func sameTitle(_ a: String, _ b: String) -> Bool {
        func plain(_ text: String) -> String {
            String(cleanTitle(text).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .unicodeScalars.filter(CharacterSet.alphanumerics.contains))
        }
        let a = plain(a), b = plain(b)
        return !a.isEmpty && !b.isEmpty && (a.contains(b) || b.contains(a))
    }

    /// Whether two titles are the same song: equal once the extras are gone, so a remix or a
    /// live version doesn't pass for the original.
    public static func sameSong(_ a: String, _ b: String) -> Bool {
        func plain(_ text: String) -> String {
            var title = cleanTitle(text)
            // Video sites put the artist first: "Daft Punk - One More Time".
            if let dash = title.range(of: " - ") { title = String(title[dash.upperBound...]) }
            return String(title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .unicodeScalars.filter(CharacterSet.alphanumerics.contains))
        }
        let a = plain(a), b = plain(b)
        return !a.isEmpty && a == b
    }

    static func cleanTitle(_ title: String) -> String {
        let extras = "feat|ft\\.|with |remaster|official|video|audio|lyric|visuali|explicit|mono|stereo|deluxe|version|edit|hd|4k|mv"
        var title = title
        for pattern in [
            #"\s*[\(\[][^\)\]]*(\#(extras))[^\)\]]*[\)\]]"#,   // (feat. X), [Official Video]
            #"\s+-\s+[^-]*(remaster|version|edit|mono|stereo|bonus|live)[^-]*$"#,  // - 2011 Remaster
            #"\s+(feat\.?|ft\.)\s.*$"#,  // feat. X with no brackets
        ] {
            title = title.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return title.trimmingCharacters(in: .whitespaces)
    }

    /// One LRCLIB record.
    public struct Record: Decodable, Sendable {
        public var duration: Double?
        public var instrumental: Bool?
        public var syncedLyrics: String?
        public var plainLyrics: String?
        public var trackName: String?
        public var artistName: String?
    }

    /// Timed lyrics from a record, if it has them and its length is close to the track's
    /// (a live or extended version would be out of step).
    public static func lyrics(from record: Record, for key: Key) -> SyncedLyrics? {
        guard record.instrumental != true, let lrc = record.syncedLyrics, matches(record, key) else { return nil }
        return SyncedLyrics(lrc: lrc)
    }

    /// Loose searches return other songs too: the names must overlap, and the length be close
    /// (a live or extended version would be out of step).
    static func matches(_ record: Record, _ key: Key) -> Bool {
        if let name = record.trackName, !sameSong(name, cleaned(key).title) { return false }
        if let artist = record.artistName, !sameTitle(artist, cleaned(key).artist) { return false }
        if let wanted = key.duration, let duration = record.duration, abs(duration - Double(wanted)) > 3 { return false }
        return true
    }
}

/// Reading Spotify's own lyrics (from Musixmatch), for songs LRCLIB doesn't have. Spotify has no
/// public lyrics API: this is what its web player asks for, with your signed-in session.
public enum SpotifyLookup {
    /// "spotify:track:ID" → ID.
    public static func trackID(fromURI uri: String) -> String? {
        let parts = uri.split(separator: ":")
        guard parts.count == 3, parts[1] == "track", parts[2].allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return String(parts[2])
    }

    public static func lyricsURL(trackID: String) -> URL? {
        URL(string: "https://spclient.wg.spotify.com/color-lyrics/v2/track/\(trackID)?format=json&vocalRemoval=false&market=from_token")
    }

    private struct Response: Decodable {
        struct Lyrics: Decodable {
            struct Line: Decodable {
                var startTimeMs: String
                var words: String
            }
            var syncType: String
            var lines: [Line]
        }
        var lyrics: Lyrics
    }

    /// Nil when the answer isn't line-timed lyrics.
    public static func lyrics(from data: Data) -> SyncedLyrics? {
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              response.lyrics.syncType == "LINE_SYNCED" else { return nil }
        let lines = response.lyrics.lines.compactMap { line -> SyncedLyrics.Line? in
            guard let ms = Double(line.startTimeMs) else { return nil }
            let words = line.words.trimmingCharacters(in: .whitespaces)
            return SyncedLyrics.Line(time: ms / 1000, text: words == "♪" ? "" : words)
        }
        return SyncedLyrics(lines: lines)
    }
}
