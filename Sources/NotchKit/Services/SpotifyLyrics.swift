import AppKit
import OSLog
import WebKit

/// Spotify's own lyrics, for songs LRCLIB doesn't have. Opt-in: you sign in to Spotify once in a
/// Peeko window. Spotify has no public lyrics API, so when a song needs it Peeko opens Spotify's
/// web player out of sight for a few seconds, keeps the access token it uses, and closes it.
/// The token lasts about an hour. This isn't allowed by Spotify's terms and can stop working
/// whenever Spotify changes its web player.
@MainActor
public final class SpotifyLyrics: NSObject {
    public static let shared = SpotifyLyrics()

    private struct Token {
        var authorization: String
        var clientToken: String
        var expiry: Date
    }

    private static let log = Logger(subsystem: Log.subsystem, category: "SpotifyLyrics")
    // Spotify serves its web player only to browsers it knows.
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    private var token: Token?
    private var webView: WKWebView?
    private var waiting: [CheckedContinuation<Token?, Never>] = []
    private var timeout: Task<Void, Never>?
    private var waitingForClientToken = false
    private var signInWindow: NSWindow?
    private var signInDone: ((Bool) -> Void)?

    // MARK: Lyrics

    /// The outer optional is nil when the lookup failed (try again later); the inner one when
    /// Spotify has no timed lyrics for the song.
    func lyrics(for key: LyricsLookup.Key) async -> SyncedLyrics?? {
        guard let trackID = await Self.playingTrackID(matching: key.title),
              let url = SpotifyLookup.lyricsURL(trackID: trackID) else { return nil }
        for attempt in 0..<2 {
            guard let token = await validToken() else { return nil }
            var request = URLRequest(url: url, timeoutInterval: 10)
            request.setValue(token.authorization, forHTTPHeaderField: "Authorization")
            if !token.clientToken.isEmpty { request.setValue(token.clientToken, forHTTPHeaderField: "client-token") }
            request.setValue("WebPlayer", forHTTPHeaderField: "app-platform")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let status = (response as? HTTPURLResponse)?.statusCode else { return nil }
            switch status {
            case 200: return .some(SpotifyLookup.lyrics(from: data))
            case 404: return .some(nil)
            case 401 where attempt == 0:
                self.token = nil  // expired early: fetch a fresh one once
            default:
                Self.log.info("Spotify lyrics answered \(status)")
                return status == 401 || status == 403 ? .some(nil) : nil
            }
        }
        return nil
    }

    /// The song Spotify's app is playing, if it's the one we're looking up.
    nonisolated private static func playingTrackID(matching title: String) async -> String? {
        await Task.detached {
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", """
            with timeout of 3 seconds
                -- Never start Spotify just to ask.
                if application id "com.spotify.client" is running then
                    tell application id "com.spotify.client" to return (id of current track) & linefeed & (name of current track)
                end if
            end timeout
            """]
            process.standardOutput = output
            process.standardError = Pipe()
            guard (try? process.run()) != nil else { return nil }
            let pid = process.processIdentifier
            let deadline = DispatchWorkItem { _ = kill(pid, SIGKILL) }
            DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: deadline)
            defer { deadline.cancel() }
            let bytes = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let lines = String(decoding: bytes, as: UTF8.self).split(separator: "\n", maxSplits: 1).map(String.init)
            guard lines.count == 2, LyricsLookup.sameTitle(lines[1], title) else { return nil }
            return SpotifyLookup.trackID(fromURI: lines[0].trimmingCharacters(in: .whitespaces))
        }.value
    }

    // MARK: Token

    private func validToken() async -> Token? {
        if let token, token.expiry > .now { return token }
        return await withCheckedContinuation { continuation in
            waiting.append(continuation)
            if webView == nil { openWebPlayer() }
        }
    }

    private func openWebPlayer() {
        let configuration = WKWebViewConfiguration()  // the default store keeps the sign-in
        configuration.userContentController.addUserScript(WKUserScript(source: Self.tokenHook, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        configuration.userContentController.add(self, name: "peeko")
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1000, height: 700), configuration: configuration)
        view.customUserAgent = Self.userAgent
        webView = view
        view.load(URLRequest(url: URL(string: "https://open.spotify.com/")!))
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            Self.log.info("Spotify web player gave no token")
            self?.finish()
        }
    }

    /// Hands out the token and closes the web player, so it holds no memory between songs.
    private func finish() {
        timeout?.cancel()
        timeout = nil
        waitingForClientToken = false
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "peeko")
        webView?.stopLoading()
        webView = nil
        let waiting = waiting
        self.waiting = []
        waiting.forEach { $0.resume(returning: token) }
    }

    /// Notes the Authorization (and client-token) header of the web player's own requests.
    private static let tokenHook = """
    (() => {
      const send = (auth, ct) => { if (auth && auth.startsWith('Bearer ')) window.webkit.messageHandlers.peeko.postMessage({ auth, ct: ct || '' }); };
      const read = (h) => {
        if (!h) return;
        const get = (name) => h instanceof Headers ? h.get(name)
          : Array.isArray(h) ? (h.find(([k]) => k.toLowerCase() === name) || [])[1]
          : h[Object.keys(h).find(k => k.toLowerCase() === name)];
        send(get('authorization'), get('client-token'));
      };
      const fetch0 = window.fetch;
      window.fetch = function (input, init) {
        try { read(init && init.headers); if (input instanceof Request) read(input.headers); } catch (e) {}
        return fetch0.apply(this, arguments);
      };
      const set0 = XMLHttpRequest.prototype.setRequestHeader;
      XMLHttpRequest.prototype.setRequestHeader = function (k, v) {
        try {
          const name = k.toLowerCase();
          if (name === 'authorization') this.peekoAuth = String(v);
          if (name === 'client-token') this.peekoClient = String(v);
          if (this.peekoAuth) send(this.peekoAuth, this.peekoClient);
        } catch (e) {}
        return set0.apply(this, arguments);
      };
    })();
    """

    // MARK: Sign in

    /// Whether a Spotify sign-in is saved in Peeko.
    public static func isSignedIn() async -> Bool {
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        return cookies.contains { $0.name == "sp_dc" && $0.domain.hasSuffix("spotify.com") }
    }

    /// Opens Spotify's sign-in page in a Peeko window; calls back once signed in (or closed).
    public func signIn(done: @escaping (Bool) -> Void) {
        if let signInWindow {
            signInWindow.makeKeyAndOrderFront(nil)
            return
        }
        signInDone = done
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 460, height: 680))
        view.customUserAgent = Self.userAgent
        view.navigationDelegate = self
        view.load(URLRequest(url: URL(string: "https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F")!))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Sign in to Spotify"
        window.contentView = view
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        signInWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func endSignIn(_ signedIn: Bool) {
        let done = signInDone
        signInDone = nil
        signInWindow?.delegate = nil
        signInWindow?.close()
        signInWindow = nil
        done?(signedIn)
    }

    /// Forgets the Spotify sign-in and token.
    public func signOut() async {
        token = nil
        let store = WKWebsiteDataStore.default()
        let records = await store.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: records.filter { $0.displayName.contains("spotify") })
    }
}

extension SpotifyLyrics: WKScriptMessageHandler {
    public func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        // Only the web player's own page, not its iframes or a page it was sent on to.
        guard message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.host == "open.spotify.com",
              let body = message.body as? [String: Any], let authorization = body["auth"] as? String else { return }
        let clientToken = (body["ct"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? token?.clientToken ?? ""
        token = Token(authorization: authorization, clientToken: clientToken, expiry: .now.addingTimeInterval(50 * 60))
        // The client token comes on a later request than the first token; wait briefly for it.
        if !clientToken.isEmpty {
            finish()
        } else if timeout != nil, !waitingForClientToken {
            // Once only: later requests mustn't keep pushing the end back.
            waitingForClientToken = true
            timeout?.cancel()
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                self?.finish()
            }
        }
    }
}

extension SpotifyLyrics: WKNavigationDelegate, NSWindowDelegate {
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView.url?.host == "open.spotify.com" else { return }
        Task {
            if await Self.isSignedIn() { endSignIn(true) }
        }
    }

    public func windowWillClose(_ notification: Notification) {
        Task {
            let signedIn = await Self.isSignedIn()
            endSignIn(signedIn)
        }
    }
}
