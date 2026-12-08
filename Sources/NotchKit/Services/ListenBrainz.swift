import Foundation
import os
import Security

/// Scrobbles songs to ListenBrainz with the user's token, kept in the Keychain. Only the artist,
/// title, album and length are sent, and only once a token is saved.
@MainActor
@Observable
public final class ListenBrainz {
    /// The ListenBrainz user the saved token belongs to, or nil when there's none.
    public private(set) var username: String?
    /// Whether songs are sent: a token is saved (tests set it without one).
    @ObservationIgnored var connected = false

    @ObservationIgnored private var playing: (track: ScrobbleTrack, since: Date, sent: Bool)?
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    @ObservationIgnored private let session: URLSession
    /// Sends one request body; replaced in tests to see what would be sent.
    @ObservationIgnored var send: ([String: Any]) -> Void = { _ in }
    private static let api = URL(string: "https://api.listenbrainz.org/1/")!
    private static let keychainService = "Peeko.ListenBrainz"
    private static let log = Logger(subsystem: Log.subsystem, category: "listenbrainz")

    public init(session: URLSession = .shared) {
        self.session = session
        username = UserDefaults.standard.string(forKey: "listenbrainz.username")
        connected = username != nil
        send = { [weak self] body in self?.submit(body) }
    }

    /// Checks the token with ListenBrainz and saves it if it's valid. Returns false if it isn't.
    public func connect(token: String) async -> Bool {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        var request = URLRequest(url: Self.api.appendingPathComponent("validate-token"))
        request.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        guard !token.isEmpty,
              let (data, _) = try? await session.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["valid"] as? Bool == true, let name = json["user_name"] as? String
        else { return false }
        Self.saveToken(token)
        username = name
        connected = true
        UserDefaults.standard.set(name, forKey: "listenbrainz.username")
        return true
    }

    public func disconnect() {
        Self.saveToken(nil)
        username = nil
        connected = false
        UserDefaults.standard.removeObject(forKey: "listenbrainz.username")
        listenTask?.cancel()
    }

    /// Call with every Now Playing change: says "playing now" when a song starts and sends the
    /// listen once enough of it has played. Pausing holds the count; seeking moves it.
    /// shortcut: a song on repeat is scrobbled once, until another song plays in between.
    public func update(_ info: NowPlayingInfo?, now: Date = Date()) {
        listenTask?.cancel()
        guard connected, let info, info.isPlaying, let track = ScrobbleTrack(info) else { return }
        if playing?.track != track {
            playing = (track, now, false)
            send(track.listenBrainzBody(listenedAt: nil))
        }
        guard let playing, !playing.sent else { return }
        let wait = track.listenedAfter - (info.elapsed(at: now) ?? 0)
        listenTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, wait)))
            guard !Task.isCancelled, let self, self.playing?.track == track else { return }
            self.playing?.sent = true
            send(track.listenBrainzBody(listenedAt: playing.since))
        }
    }

    /// shortcut: a listen that fails to send (offline) is dropped, not queued for later.
    private func submit(_ body: [String: Any]) {
        guard let token = Self.token(), let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: Self.api.appendingPathComponent("submit-listens"))
        request.httpMethod = "POST"
        request.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        Task {
            let status = (try? await session.data(for: request))?.1 as? HTTPURLResponse
            if status?.statusCode != 200 { Self.log.info("ListenBrainz answered \(status?.statusCode ?? -1)") }
        }
    }

    // MARK: Keychain

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService]
    }

    private static func token() -> String? {
        var item: CFTypeRef?
        var search = query
        search[kSecReturnData as String] = true
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func saveToken(_ token: String?) {
        SecItemDelete(query as CFDictionary)
        guard let token else { return }
        var item = query
        item[kSecValueData as String] = Data(token.utf8)
        SecItemAdd(item as CFDictionary, nil)
    }
}
