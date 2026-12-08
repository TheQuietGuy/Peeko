import Foundation

/// Runs a short AppleScript through /usr/bin/osascript, off the main thread, and returns what it
/// printed. Nil if it failed or took longer than 5 seconds (an app stuck on a dialog).
enum OSAScript {
    nonisolated static func run(_ source: String) async -> String? {
        await Task.detached {
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", source]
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
            return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }.value
    }
}

/// The heart on Apple Music's current song ("favorited" since macOS 14).
enum MusicFavorite {
    /// The current song's state, flipped first when `toggle` is true. Nil if Music didn't answer.
    static func state(toggle: Bool = false) async -> Bool? {
        switch await OSAScript.run(script(toggle: toggle)) {
        case "true": true
        case "false": false
        default: nil
        }
    }

    static func script(toggle: Bool) -> String {
        """
        with timeout of 3 seconds
            -- Never start Music just to ask.
            if application id "com.apple.Music" is running then
                tell application id "com.apple.Music"
                    set t to current track
                    \(toggle ? "set favorited of t to not (favorited of t)" : "")
                    return favorited of t
                end tell
            end if
        end timeout
        """
    }
}
