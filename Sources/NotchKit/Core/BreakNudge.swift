import Foundation

/// Decides when to suggest resting your eyes: after `every` seconds at the Mac, in a pause
/// between keystrokes, and never during a call or a focus session. Time away counts as a break.
struct BreakNudge {
    private var since: Date?
    private var lastTick: Date?
    /// Away this long and the count starts again.
    static let away: TimeInterval = 120
    /// A pause this long means you're between things.
    static let pause: TimeInterval = 3

    mutating func isDue(now: Date, every: TimeInterval, idle: TimeInterval, busy: Bool) -> Bool {
        defer { lastTick = now }
        // Idle a while, or the Mac slept through the last few checks.
        if idle >= Self.away || lastTick.map({ now.timeIntervalSince($0) >= Self.away }) == true {
            since = now
            return false
        }
        guard let since else { self.since = now; return false }
        guard now.timeIntervalSince(since) >= every, idle >= Self.pause, !busy else { return false }
        self.since = now
        return true
    }
}
