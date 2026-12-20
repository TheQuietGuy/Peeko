import Foundation
import Observation

@MainActor
@Observable
public final class StopwatchService {
    public private(set) var stopwatch: Stopwatch?
    /// What you're doing, when you said: an anchor shown under the notch while the time runs.
    public private(set) var label: String?
    @ObservationIgnored private let now: () -> Date

    public init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    /// Running, or paused with time on it.
    public var isActive: Bool { stopwatch != nil }

    public func elapsed(at date: Date) -> TimeInterval {
        stopwatch?.elapsed(at: date) ?? 0
    }

    public func start() {
        var watch = stopwatch ?? Stopwatch()
        watch.start(now: now())
        stopwatch = watch
    }

    public func pause() {
        stopwatch?.pause(now: now())
    }

    public func togglePause() {
        guard let stopwatch else { return start() }
        if stopwatch.isRunning { pause() } else { start() }
    }

    public func reset() {
        stopwatch = nil
        label = nil
    }

    /// A fresh stopwatch for one thing. A blank label is just a stopwatch.
    public func begin(label: String) {
        reset()
        let text = label.trimmingCharacters(in: .whitespacesAndNewlines)
        self.label = text.isEmpty ? nil : String(text.prefix(80))
        start()
    }
}
