import Foundation

/// A song worth scrobbling: it has an artist and a title, and is at least 30 seconds long.
public struct ScrobbleTrack: Equatable, Sendable {
    public var artist: String
    public var title: String
    public var album: String
    public var duration: TimeInterval

    public init?(_ info: NowPlayingInfo) {
        guard !info.artist.isEmpty, !info.title.isEmpty, let duration = info.duration, duration >= 30 else { return nil }
        artist = info.artist
        title = info.title
        album = info.album
        self.duration = duration
    }

    /// How far in it counts as listened to: half the song or 4 minutes, whichever comes first,
    /// the rule Last.fm and ListenBrainz share.
    public var listenedAfter: TimeInterval { min(duration / 2, 240) }

    /// The body ListenBrainz's submit-listens endpoint takes.
    public func listenBrainzBody(listenedAt: Date?) -> [String: Any] {
        var metadata: [String: Any] = ["artist_name": artist, "track_name": title,
                                       "additional_info": ["duration_ms": Int(duration * 1000), "submission_client": "Peeko"]]
        if !album.isEmpty { metadata["release_name"] = album }
        var listen: [String: Any] = ["track_metadata": metadata]
        if let listenedAt { listen["listened_at"] = Int(listenedAt.timeIntervalSince1970) }
        return ["listen_type": listenedAt == nil ? "playing_now" : "single", "payload": [listen]]
    }
}
