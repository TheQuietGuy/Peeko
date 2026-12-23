import CoreAudio
import Foundation

/// How loud the user set one app. 100 % and not muted means Peeko leaves its sound alone.
public struct AppVolume: Equatable, Sendable {
    public var level: Double
    public var isMuted: Bool

    public static let full = AppVolume()

    public init(level: Double = 1, isMuted: Bool = false) {
        self.level = level.isFinite ? min(max(level, 0), 1) : 1
        self.isMuted = isMuted
    }

    /// Where a drag on the slider ends up: the last few percent snap to full, so an app is easy
    /// to hand back untouched.
    public static func dragged(to value: Double) -> AppVolume {
        AppVolume(level: value > 0.97 ? 1 : value)
    }

    public var isFull: Bool { level >= 1 && !isMuted }

    /// What each sample is multiplied by. Squared, because ears hear loudness on a curve: half
    /// way along the slider sounds about half as loud.
    public var gain: Float { isMuted ? 0 : Float(level * level) }

    /// What the slider and its number show.
    public var shown: Double { isMuted ? 0 : level }
}

/// An app with sound, and every Core Audio process that plays it (a browser plays from a helper).
public struct AppSound: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var pid: pid_t
    public var processes: [AudioObjectID]
    public var isPlaying: Bool

    public init(id: String, name: String, pid: pid_t, processes: [AudioObjectID], isPlaying: Bool) {
        self.id = id
        self.name = name
        self.pid = pid
        self.processes = processes
        self.isPlaying = isPlaying
    }

    /// One entry per app, by name, with its processes gathered in a steady order.
    public static func merged(_ sounds: [AppSound]) -> [AppSound] {
        var byID: [String: AppSound] = [:]
        for sound in sounds {
            guard var app = byID[sound.id] else { byID[sound.id] = sound; continue }
            app.processes = Set(app.processes + sound.processes).sorted()
            app.isPlaying = app.isPlaying || sound.isPlaying
            byID[sound.id] = app
        }
        return byID.values.sorted { ($0.name.lowercased(), $0.id) < ($1.name.lowercased(), $1.id) }
    }
}

/// Copies an app's sound to the speakers at a new volume. Runs on the audio thread: it never
/// allocates or waits.
enum VolumeMixer {
    /// Copies `input` to `output`, moving evenly from one gain to the other so a drag doesn't
    /// crackle. Extra speaker channels repeat the last one the app has. True if there was any sound.
    static func copy(_ input: AudioBuffer, to output: AudioBuffer, from start: Float, to end: Float) -> Bool {
        guard let source = input.mData?.assumingMemoryBound(to: Float.self),
              let target = output.mData?.assumingMemoryBound(to: Float.self) else { return false }
        let inputs = max(Int(input.mNumberChannels), 1), outputs = max(Int(output.mNumberChannels), 1)
        let stride = MemoryLayout<Float>.size
        let frames = min(Int(input.mDataByteSize) / (stride * inputs), Int(output.mDataByteSize) / (stride * outputs))
        guard frames > 0 else { return false }
        let step = (end - start) / Float(frames)
        var heard = false
        for frame in 0..<frames {
            let gain = start + step * Float(frame + 1)
            for channel in 0..<outputs {
                let sample = source[frame * inputs + min(channel, inputs - 1)]
                if sample != 0 { heard = true }
                target[frame * outputs + channel] = sample * gain
            }
        }
        return heard
    }
}
