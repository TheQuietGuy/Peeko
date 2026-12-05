import Foundation

/// What a peeko:// link asks for, so scripts, Shortcuts and Raycast can drive the notch:
///
///     open -g "peeko://timer?minutes=10"
///     open -g "peeko://focus"                       # Pomodoro, your usual length
///     make && open -g "peeko://done?title=Build"    # or …&ok=0 for "Build failed"
///     open -g "peeko://open/countdowns"             # a tile that only shows something
public enum PeekoLink: Equatable, Sendable {
    case timer(minutes: Int)
    case focus(minutes: Int?)
    case done(title: String, succeeded: Bool)
    case open(LauncherItem)

    /// Tiles a link may open. A web page can open links too (after asking once), so not the
    /// camera, copies, calendar or notes, which could end up on a shared screen, nor tiles that
    /// change a setting.
    static let openable: [LauncherItem] = [.nowPlaying, .timer, .stopwatch, .countdowns, .stats, .colors]

    public init?(_ url: URL) {
        guard url.scheme?.lowercased() == "peeko", let host = url.host?.lowercased() else { return nil }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { query.first { $0.name == name }?.value }
        let minutes = value("minutes").flatMap(Int.init).map { min(max($0, 1), 24 * 60) }
        switch host {
        case "timer":
            guard let minutes else { return nil }
            self = .timer(minutes: minutes)
        case "focus":
            self = .focus(minutes: minutes)
        case "done":
            // Anything can open a link: keep the text short and on one line.
            let title = (value("title") ?? "").components(separatedBy: .newlines).joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
            guard !title.isEmpty else { return nil }
            self = .done(title: String(title.prefix(60)), succeeded: value("ok") != "0")
        case "open":
            let name = url.pathComponents.dropFirst().first?.lowercased() ?? ""
            guard let item = Self.openable.first(where: { $0.rawValue.lowercased() == name }) else { return nil }
            self = .open(item)
        default:
            return nil
        }
    }
}
