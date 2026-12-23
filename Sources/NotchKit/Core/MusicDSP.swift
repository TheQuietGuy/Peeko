import Foundation

// MARK: Notes and scales

public enum NoteName {
    static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

    /// "A4" for 69.
    public static func of(_ note: Int) -> String {
        names[((note % 12) + 12) % 12] + String(note / 12 - 1)
    }

    /// "A" for any A.
    public static func pitchClass(_ pc: Int) -> String { names[((pc % 12) + 12) % 12] }
}

/// A key to play in: its root (0 = C) and whether it's major or minor.
public struct MusicKey: Equatable, Sendable, Codable {
    public var root: Int
    public var minor: Bool
    public init(root: Int, minor: Bool) { self.root = ((root % 12) + 12) % 12; self.minor = minor }

    public var title: String { NoteName.pitchClass(root) + (minor ? " minor" : " major") }

    static let majorSteps = [0, 2, 4, 5, 7, 9, 11]
    static let minorSteps = [0, 2, 3, 5, 7, 8, 10]

    public func contains(_ note: Int) -> Bool {
        (minor ? Self.minorSteps : Self.majorSteps).contains(((note - root) % 12 + 12) % 12)
    }

    /// The nearest note in the key, rounding down on a tie, so no key sounds wrong.
    public func snap(_ note: Int) -> Int {
        if contains(note) { return note }
        return contains(note - 1) ? note - 1 : note + 1
    }

    /// The major pentatonic (minor pentatonic in minor): five notes that all sound good together.
    public var pentatonic: [Int] { minor ? [0, 3, 5, 7, 10] : [0, 2, 4, 7, 9] }
}

// MARK: Beat and tempo

/// Finds beats in the music bars' levels: a beat is a sudden rise in loudness across the bands
/// (spectral flux) well above the recent norm. The tempo is the median gap between beats,
/// folded into 70–180 BPM so it doesn't read half or double.
public struct BeatDetector: Sendable {
    private var previous: [Double] = []
    private var recentFlux: [Double] = []
    private var beatTimes: [TimeInterval] = []
    private var lastBeat: TimeInterval = -1

    /// How many updates of flux set the norm (about 1.5 s at 30 a second).
    static let history = 45
    /// Beats closer than this are the same beat.
    static let refractory: TimeInterval = 0.28

    public init() {}

    /// Feeds one update of band levels (0…1). True when this update is a beat.
    public mutating func feed(_ levels: [Double], at time: TimeInterval) -> Bool {
        defer { previous = levels }
        guard previous.count == levels.count else { return false }
        // The bass bands count double: kicks carry the beat.
        let flux = zip(levels, previous).enumerated().reduce(0.0) { sum, item in
            sum + max(0, item.element.0 - item.element.1) * (item.offset < 2 ? 2 : 1)
        }
        recentFlux.append(flux)
        if recentFlux.count > Self.history { recentFlux.removeFirst() }
        guard recentFlux.count >= 8 else { return false }
        let sorted = recentFlux.sorted()
        let median = sorted[sorted.count / 2]
        guard flux > median * 1.8 + 0.08, time - lastBeat >= Self.refractory else { return false }
        lastBeat = time
        beatTimes.append(time)
        beatTimes.removeAll { time - $0 > 8 }
        return true
    }

    /// Beats per minute, once there are enough beats to tell.
    public var bpm: Int? {
        guard beatTimes.count >= 5 else { return nil }
        let gaps = zip(beatTimes.dropFirst(), beatTimes).map { $0 - $1 }.sorted()
        var tempo = 60 / gaps[gaps.count / 2]
        while tempo < 70 { tempo *= 2 }
        while tempo > 180 { tempo /= 2 }
        return Int(tempo.rounded())
    }

    public mutating func reset() { self = BeatDetector() }
}

// MARK: Key

/// Guesses the key of what's playing from how much of each of the twelve notes it hears
/// (a chroma vector), matched against Krumhansl–Kessler's profiles of how much each note
/// belongs in each key. Right more often than not on pop; the guess comes with how sure it is.
public struct KeyDetector: Sendable {
    public private(set) var chroma = [Double](repeating: 0, count: 12)

    static let majorProfile = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
    static let minorProfile = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]

    public init() {}

    /// Adds a frame of chroma, slowly forgetting older ones (about 20 s to fade).
    public mutating func feed(_ frame: [Double]) {
        guard frame.count == 12 else { return }
        let total = frame.reduce(0, +)
        guard total > 0 else { return }
        for i in 0..<12 { chroma[i] = chroma[i] * 0.995 + frame[i] / total }
    }

    /// The best-fitting key and how far ahead of the runner-up it is (0…1).
    public var estimate: (key: MusicKey, confidence: Double)? {
        guard chroma.contains(where: { $0 > 0 }) else { return nil }
        var scores: [(MusicKey, Double)] = []
        for root in 0..<12 {
            for minor in [false, true] {
                let profile = minor ? Self.minorProfile : Self.majorProfile
                let rotated = (0..<12).map { profile[(($0 - root) % 12 + 12) % 12] }
                scores.append((MusicKey(root: root, minor: minor), Self.correlation(chroma, rotated)))
            }
        }
        scores.sort { $0.1 > $1.1 }
        return (scores[0].0, max(0, min(1, (scores[0].1 - scores[1].1) * 5)))
    }

    static func correlation(_ a: [Double], _ b: [Double]) -> Double {
        let ma = a.reduce(0, +) / 12, mb = b.reduce(0, +) / 12
        var num = 0.0, da = 0.0, db = 0.0
        for i in 0..<12 {
            num += (a[i] - ma) * (b[i] - mb)
            da += (a[i] - ma) * (a[i] - ma)
            db += (b[i] - mb) * (b[i] - mb)
        }
        return da > 0 && db > 0 ? num / (da * db).squareRoot() : 0
    }

    public mutating func reset() { chroma = [Double](repeating: 0, count: 12) }
}

// MARK: Pitch

/// The tuner's ear: YIN (de Cheveigné & Kawahara, 2002), which finds the period of a voice or
/// string by how well the sound matches itself shifted in time.
public enum PitchDetector {
    /// The fundamental in hertz, or nil for silence or noise.
    public static func frequency(_ samples: [Float], sampleRate: Double, threshold: Float = 0.12) -> Double? {
        let half = samples.count / 2
        // E1 (41 Hz) up to about C7.
        let minLag = max(2, Int(sampleRate / 2100))
        let maxLag = min(half - 1, Int(sampleRate / 40))
        guard maxLag > minLag else { return nil }
        var energy: Float = 0
        for s in samples { energy += s * s }
        guard energy / Float(samples.count) > 1e-6 else { return nil }
        var diff = [Float](repeating: 0, count: maxLag + 1)
        for lag in 1...maxLag {
            var sum: Float = 0
            for i in 0..<half {
                let d = samples[i] - samples[i + lag]
                sum += d * d
            }
            diff[lag] = sum
        }
        // Cumulative mean normalised difference.
        var running: Float = 0
        var cmnd = [Float](repeating: 1, count: maxLag + 1)
        for lag in 1...maxLag {
            running += diff[lag]
            cmnd[lag] = running > 0 ? diff[lag] * Float(lag) / running : 1
        }
        var lag = minLag
        while lag < maxLag {
            if cmnd[lag] < threshold {
                while lag + 1 < maxLag, cmnd[lag + 1] < cmnd[lag] { lag += 1 }
                break
            }
            lag += 1
        }
        guard lag < maxLag else { return nil }
        // Parabolic interpolation between neighbouring lags for sub-sample accuracy.
        let a = cmnd[lag - 1], b = cmnd[lag], c = cmnd[lag + 1]
        let denom = a - 2 * b + c
        let shift = denom != 0 ? Double((a - c) / (2 * denom)) : 0
        return sampleRate / (Double(lag) + shift)
    }

    /// The nearest note and how many cents sharp (positive) or flat it is.
    public static func nearest(_ frequency: Double) -> (note: Int, cents: Double) {
        let exact = 69 + 12 * log2(frequency / 440)
        let note = Int(exact.rounded())
        return (note, (exact - Double(note)) * 100)
    }
}

// MARK: Drums

public enum DrumSound: Int, CaseIterable, Sendable {
    case kick, snare, hat, clap

    public var title: String {
        switch self {
        case .kick: "Kick"
        case .snare: "Snare"
        case .hat: "Hat"
        case .clap: "Clap"
        }
    }
}

/// Four drum sounds made from scratch, so there are no samples to ship: a falling sine for the
/// kick, tone and noise for the snare, bright short noise for the hat, a triple burst for the
/// clap. Plus the metronome's click.
public struct DrumKit: Sendable {
    let sampleRate: Double
    private var age = [Int](repeating: Int.max / 2, count: DrumSound.allCases.count)
    private var clickAge = Int.max / 2
    private var accent = false
    private var kickPhase = 0.0
    private var seed: UInt32 = 12_345
    private var hatLow: Float = 0

    public init(sampleRate: Double) { self.sampleRate = sampleRate }

    public mutating func hit(_ sound: DrumSound) {
        age[sound.rawValue] = 0
        if sound == .kick { kickPhase = 0 }
    }

    /// The metronome: a higher click on the first beat of the bar.
    public mutating func click(accent: Bool) { clickAge = 0; self.accent = accent }

    /// True while any sound is still ringing.
    var isSilent: Bool { age.allSatisfy { Double($0) > sampleRate * 0.6 } && Double(clickAge) > sampleRate * 0.05 }

    private mutating func noise() -> Float {
        seed = seed &* 1_664_525 &+ 1_013_904_223
        return Float(seed >> 8) / Float(1 << 23) - 1
    }

    /// Adds the drums into `out`.
    public mutating func render(into out: UnsafeMutablePointer<Float>, count: Int, volume: Float) {
        guard !isSilent else { return }
        let sr = Float(sampleRate)
        for i in 0..<count {
            var s: Float = 0
            let n = noise()
            // Kick: 150 Hz falling to 45 Hz over about 80 ms.
            let tk = Float(age[0]) / sr
            if tk < 0.5 {
                let f = 45 + 105 * expf(-tk * 30)
                kickPhase += Double(f / sr)
                s += sinf(Float(kickPhase) * 2 * .pi) * expf(-tk * 7) * 0.9
            }
            let ts = Float(age[1]) / sr
            if ts < 0.3 {
                s += (sinf(2 * .pi * 190 * ts) * 0.4 + n * 0.6) * expf(-ts * 18) * 0.6
            }
            let th = Float(age[2]) / sr
            if th < 0.1 {
                // A crude high-pass: noise minus its own low part.
                hatLow += (n - hatLow) * 0.3
                s += (n - hatLow) * expf(-th * 60) * 0.35
            }
            let tc = Float(age[3]) / sr
            if tc < 0.3 {
                // Three quick bursts, then a short tail.
                let burst = tc.truncatingRemainder(dividingBy: 0.011)
                let env = tc < 0.033 ? expf(-burst * 300) : expf(-(tc - 0.033) * 25)
                s += n * env * 0.5
            }
            let tm = Float(clickAge) / sr
            if tm < 0.03 {
                s += sinf(2 * .pi * (accent ? 1760 : 1320) * tm) * expf(-tm * 150) * 0.5
            }
            out[i] += s * volume
            for j in age.indices { age[j] += 1 }
            clickAge += 1
        }
    }
}

/// A 16-step pattern per drum, one bit per step, so the audio thread can copy it freely.
public struct DrumPattern: Equatable, Sendable, Codable {
    public var rows: [UInt16] = [0x1111, 0x1010, 0x5555, 0x0000]

    public init() {}

    public func isOn(_ sound: DrumSound, step: Int) -> Bool { rows[sound.rawValue] & (1 << step) != 0 }
    public mutating func toggle(_ sound: DrumSound, step: Int) { rows[sound.rawValue] ^= (1 << step) }
    public mutating func set(_ sound: DrumSound, step: Int) { rows[sound.rawValue] |= (1 << step) }
    public mutating func clear() { rows = [0, 0, 0, 0] }
}

/// Notices when a listener has heard nothing for too long: half a minute, or a few seconds when
/// it's only checking whether sound came back.
struct SilenceWatch {
    var isRetry = false
    private var since: TimeInterval?

    mutating func isTooLong(silent: Bool, at time: TimeInterval) -> Bool {
        guard silent else {
            since = nil
            isRetry = false
            return false
        }
        let start = since ?? time
        since = start
        return time - start >= (isRetry ? 3 : 30)
    }
}
