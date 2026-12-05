import CoreGraphics
import Foundation

/// The frame cap for motion Peeko draws itself. On a 120 Hz screen a SwiftUI animation redraws
/// 120 times a second; 30 looks the same for a filling lyric and costs a quarter of the work.
public enum AnimationClock {
    public static let fps: Double = 30
    /// No schedule runs longer than this (a broken lyric timestamp mustn't queue hours of frames).
    static let longest: TimeInterval = 120

    /// Frame times from `start` to `end`, `fps` a second, for a TimelineView's explicit schedule.
    /// The last one lands on `end`, then the clock stops.
    public static func frames(from start: Date, to end: Date, fps: Double = fps) -> [Date] {
        let span = min(end.timeIntervalSince(start), longest)
        guard span > 0, fps > 0 else { return [start] }
        let step = 1 / fps
        let count = Int((span / step).rounded(.up))
        return (0...count).map { start.addingTimeInterval(min(Double($0) * step, span)) }
    }
}

/// How far the sung line's fill has got.
public enum LyricSweep {
    /// `elapsed` seconds into a line of `seconds` when it appeared at `shownAt`, at `rate`.
    public static func progress(seconds: TimeInterval, elapsed: TimeInterval, rate: Double, playing: Bool,
                                shownAt: Date, at date: Date) -> CGFloat {
        guard seconds > 0 else { return 1 }
        let speed = rate > 0 ? rate : 1
        let now = elapsed + (playing ? date.timeIntervalSince(shownAt) * speed : 0)
        return CGFloat(min(max(now / seconds, 0), 1))
    }

    /// When the fill reaches the end.
    public static func end(seconds: TimeInterval, elapsed: TimeInterval, rate: Double, shownAt: Date) -> Date {
        shownAt.addingTimeInterval(max(seconds - elapsed, 0) / (rate > 0 ? rate : 1))
    }
}
