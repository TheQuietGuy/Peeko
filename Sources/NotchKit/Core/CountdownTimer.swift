import Foundation

/// What a timer is for. Focus sessions and their breaks are timers that offer the next step
/// when they end.
public enum TimerMode: String, Equatable, Sendable {
    case plain
    case focus
    case rest

    /// The step offered when this one ends.
    public var next: TimerMode? {
        switch self {
        case .plain: nil
        case .focus: .rest
        case .rest: .focus
        }
    }
}

/// The pill's own timer. A value type with an injected clock so it can be
/// tested without waiting.
public struct CountdownTimer: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case running(endDate: Date)
        case paused(remaining: TimeInterval)
        case finished
    }

    public private(set) var duration: TimeInterval
    public private(set) var phase: Phase
    public let mode: TimerMode

    public static let minimumDuration: TimeInterval = 1
    public static let maximumDuration: TimeInterval = 24 * 3600

    public init(duration: TimeInterval, now: Date, mode: TimerMode = .plain) {
        let clamped = min(max(duration, Self.minimumDuration), Self.maximumDuration)
        self.duration = clamped
        self.mode = mode
        self.phase = .running(endDate: now.addingTimeInterval(clamped))
    }

    public func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .running(let endDate): max(0, endDate.timeIntervalSince(now))
        case .paused(let remaining): remaining
        case .finished: 0
        }
    }

    /// 0 at the start, 1 when done.
    public func progress(at now: Date) -> Double {
        guard duration > 0 else { return 1 }
        return min(max(1 - remaining(at: now) / duration, 0), 1)
    }

    public var isRunning: Bool {
        if case .running = phase { return true }
        return false
    }

    public var isPaused: Bool {
        if case .paused = phase { return true }
        return false
    }

    public var isFinished: Bool { phase == .finished }

    public var endDate: Date? {
        if case .running(let endDate) = phase { return endDate }
        return nil
    }

    public mutating func pause(now: Date) {
        guard case .running = phase else { return }
        phase = .paused(remaining: remaining(at: now))
    }

    public mutating func resume(now: Date) {
        guard case .paused(let remaining) = phase else { return }
        phase = .running(endDate: now.addingTimeInterval(remaining))
    }

    /// Adds time to a running or paused timer, e.g. "+1 min".
    public mutating func add(_ seconds: TimeInterval, now: Date) {
        switch phase {
        case .running(let endDate):
            let newRemaining = min(endDate.timeIntervalSince(now) + seconds, Self.maximumDuration)
            phase = .running(endDate: now.addingTimeInterval(max(newRemaining, 0)))
            duration = min(duration + seconds, Self.maximumDuration)
        case .paused(let remaining):
            phase = .paused(remaining: min(max(remaining + seconds, 0), Self.maximumDuration))
            duration = min(duration + seconds, Self.maximumDuration)
        case .finished:
            break
        }
    }

    /// Moves a running timer to `.finished` once its end date has passed.
    @discardableResult
    public mutating func finishIfDue(now: Date) -> Bool {
        guard case .running(let endDate) = phase, now >= endDate else { return false }
        phase = .finished
        return true
    }
}

/// Minutes of finished focus sessions per day, for "today" and the streak of days in a row.
public struct FocusLog: Equatable, Sendable {
    /// "yyyy-MM-dd" → minutes. Kept to the last 60 days.
    public private(set) var days: [String: Int]

    public init(days: [String: Int] = [:]) {
        self.days = days
    }

    public mutating func add(minutes: Int, on date: Date, calendar: Calendar = .current) {
        guard minutes > 0 else { return }
        days[Self.key(date, calendar), default: 0] += minutes
        let oldest = Self.key(calendar.date(byAdding: .day, value: -60, to: date) ?? date, calendar)
        days = days.filter { $0.key > oldest }
    }

    public func minutes(on date: Date, calendar: Calendar = .current) -> Int {
        days[Self.key(date, calendar)] ?? 0
    }

    /// Days in a row with focus, ending today (or yesterday, so it doesn't reset before you start).
    public func streak(on date: Date, calendar: Calendar = .current) -> Int {
        var day = minutes(on: date, calendar: calendar) > 0 ? date : calendar.date(byAdding: .day, value: -1, to: date) ?? date
        var count = 0
        while minutes(on: day, calendar: calendar) > 0 {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    private static func key(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
