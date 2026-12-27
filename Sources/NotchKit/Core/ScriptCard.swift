import Foundation

/// A live card any script can put in the notch by writing a small JSON file:
///
///     {"title": "Backup", "detail": "42 of 90 files", "progress": 0.47, "symbol": "externaldrive", "color": "#30D158"}
///
/// Only text, a number and an https link: a card can't run anything.
public struct ScriptCard: Equatable, Sendable, Identifiable {
    public enum Outcome: String, Sendable { case done, failed }

    /// The file's name.
    public var id: String
    public var title: String
    public var detail: String
    public var progress: Double?
    public var symbol: String
    public var color: PickedColor?
    public var link: URL?
    public var outcome: Outcome?
    public var updated: Date

    public static let maximumBytes = 64 * 1024
    public static let maximumCards = 16
    /// Untouched this long, a card is dimmed and no longer shows beside the camera.
    public static let staleAfter: TimeInterval = 10 * 60

    public init?(id: String, json: Data, updated: Date) {
        struct File: Decodable {
            var title: String
            var detail, symbol, color, url, state: String?
            var progress: Double?
        }
        guard json.count <= Self.maximumBytes, let file = try? JSONDecoder().decode(File.self, from: json) else { return nil }
        func line(_ text: String, _ limit: Int) -> String {
            String(text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces).prefix(limit))
        }
        title = line(file.title, 60)
        guard !title.isEmpty else { return nil }
        self.id = id
        detail = line(file.detail ?? "", 120)
        progress = file.progress.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        symbol = line(file.symbol ?? "bolt.fill", 60)
        color = file.color.flatMap(PickedColor.init(hex:))
        link = file.url.flatMap(URL.init(string:)).flatMap { $0.scheme?.lowercased() == "https" && $0.host != nil ? $0 : nil }
        outcome = file.state.flatMap(Outcome.init(rawValue:))
        self.updated = updated
    }

    public func isStale(at now: Date) -> Bool { now.timeIntervalSince(updated) > Self.staleAfter }
    /// Still going, so it earns a place beside the camera.
    public func isRunning(at now: Date) -> Bool { outcome == nil && !isStale(at: now) }
}
