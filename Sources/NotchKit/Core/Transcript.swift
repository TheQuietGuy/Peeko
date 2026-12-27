import Foundation

/// What Live Captions heard: finished lines, and the words still being worked out.
public struct Transcript: Equatable, Sendable {
    public struct Line: Equatable, Sendable, Identifiable {
        public var id = UUID()
        public var text: String
        public var at: Date
    }

    public private(set) var lines: [Line] = []
    /// The latest guess, replaced as more is heard.
    public private(set) var guess = ""

    /// About eight hours of talking; the oldest lines go first.
    static let capacity = 5000

    public init() {}

    public var isEmpty: Bool { lines.isEmpty && guess.isEmpty }

    public mutating func hear(_ text: String, isFinal: Bool, at date: Date = Date()) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isFinal else { guess = text; return }
        guess = ""
        guard !text.isEmpty else { return }
        lines.append(Line(text: text, at: date))
        if lines.count > Self.capacity { lines.removeFirst(lines.count - Self.capacity) }
    }

    /// Listening stopped: the last guess is as good as it gets.
    public mutating func settle(at date: Date = Date()) {
        hear(guess, isFinal: true, at: date)
    }

    public var text: String {
        (lines.map(\.text) + (guess.isEmpty ? [] : [guess])).joined(separator: "\n")
    }

    /// The last words, for the lines under the closed notch: at most `limit` characters, cut
    /// between words.
    public func caption(limit: Int) -> String {
        let recent = (lines.suffix(3).map(\.text) + [guess]).filter { !$0.isEmpty }.joined(separator: " ")
        guard recent.count > limit else { return recent }
        let tail = recent.suffix(limit)
        guard let space = tail.firstIndex(of: " ") else { return String(tail) }
        return String(tail[tail.index(after: space)...])
    }
}
