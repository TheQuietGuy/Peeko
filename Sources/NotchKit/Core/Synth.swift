import Foundation

/// The synth's oscillator shapes, from soft to bright.
public enum SynthWave: String, CaseIterable, Sendable, Codable {
    case sine, triangle, saw, square

    public var title: String {
        switch self {
        case .sine: "Sine"
        case .triangle: "Triangle"
        case .saw: "Saw"
        case .square: "Square"
        }
    }

    public var symbol: String {
        switch self {
        case .sine: "waveform.path"
        case .triangle: "triangle"
        case .saw: "waveform.path.ecg"
        case .square: "square"
        }
    }
}

/// Everything you can turn on the synth. Plain values, copied to the audio thread whole.
public struct SynthPatch: Equatable, Sendable, Codable {
    public var wave: SynthWave = .saw
    /// Seconds.
    public var attack: Double = 0.01
    public var release: Double = 0.35
    /// 0 (dark) to 1 (open).
    public var cutoff: Double = 0.7
    /// 0 to 1; near 1 it sings.
    public var resonance: Double = 0.2
    /// 0 to 1, overall loudness.
    public var volume: Double = 0.6

    public init() {}

    /// The filter's corner in hertz: cutoff on a log scale from 80 Hz to 16 kHz, like hearing.
    var cutoffHz: Double { 80 * pow(200, min(max(cutoff, 0), 1)) }
}

/// Starting points for the synth, each a full set of knobs.
public enum SynthPreset: String, CaseIterable, Sendable {
    case classic, keys, bass, glass, dream

    public var title: String {
        switch self {
        case .classic: "Classic"
        case .keys: "Keys"
        case .bass: "Bass"
        case .glass: "Glass"
        case .dream: "Dream"
        }
    }

    public var patch: SynthPatch {
        var p = SynthPatch()
        switch self {
        case .classic: break
        case .keys: p.wave = .triangle; p.attack = 0.005; p.release = 0.6; p.cutoff = 0.8; p.resonance = 0.1
        case .bass: p.wave = .square; p.attack = 0.005; p.release = 0.15; p.cutoff = 0.35; p.resonance = 0.55
        case .glass: p.wave = .sine; p.attack = 0.02; p.release = 1.2; p.cutoff = 1; p.resonance = 0
        case .dream: p.wave = .triangle; p.attack = 0.6; p.release = 2.5; p.cutoff = 0.55; p.resonance = 0.25
        }
        return p
    }
}

/// A key going down or up, sent from the keyboard to the audio thread.
public struct SynthNoteEvent: Equatable, Sendable {
    public var note: Int
    public var on: Bool
    public init(note: Int, on: Bool) { self.note = note; self.on = on }
}

/// The sound itself: eight voices, each an oscillator through a resonant low-pass filter and an
/// attack/release envelope. A value type with no allocation in `render`, so it can run on the
/// audio thread.
public struct SynthCore: Sendable {
    public static let voiceCount = 8
    public var patch = SynthPatch()
    let sampleRate: Double
    private var voices: [Voice]
    private var age = 0

    struct Voice: Sendable {
        var note = -1
        var frequency = 0.0
        var phase = 0.0
        var gate = false
        var level = 0.0
        var started = 0
        // The filter's two states (a state-variable filter, solved the "TPT" way, so it stays
        // stable as cutoff moves).
        var low = 0.0
        var band = 0.0
        var isSilent: Bool { !gate && level < 0.0001 }
    }

    public init(sampleRate: Double) {
        self.sampleRate = max(sampleRate, 8000)
        voices = Array(repeating: Voice(), count: Self.voiceCount)
    }

    /// Equal temperament, A4 (note 69) at 440 Hz.
    public static func frequency(of note: Int) -> Double { 440 * pow(2, Double(note - 69) / 12) }

    /// Notes being held or still ringing out.
    public var soundingNotes: [Int] { voices.filter { !$0.isSilent }.map(\.note) }

    public mutating func handle(_ event: SynthNoteEvent) {
        age += 1
        if event.on {
            // The same key again retriggers its voice; otherwise a free one, else the oldest.
            let index = voices.firstIndex { $0.note == event.note && !$0.isSilent }
                ?? voices.firstIndex(where: \.isSilent)
                ?? voices.indices.min { voices[$0].started < voices[$1].started }!
            let fresh = voices[index].note != event.note || voices[index].isSilent
            voices[index].note = event.note
            voices[index].frequency = Self.frequency(of: event.note)
            voices[index].gate = true
            voices[index].started = age
            if fresh { voices[index].phase = 0 }
        } else {
            for index in voices.indices where voices[index].note == event.note { voices[index].gate = false }
        }
    }

    public mutating func releaseAll() {
        for index in voices.indices { voices[index].gate = false }
    }

    /// Fills `count` mono samples. Soft-clipped, so eight loud voices never crack the speakers.
    public mutating func render(into out: UnsafeMutablePointer<Float>, count: Int) {
        let attackStep = 1 / max(patch.attack * sampleRate, 1)
        // Exponential release: falls to about 0.1% over `release` seconds.
        let releaseFactor = exp(-6.9 / max(patch.release * sampleRate, 1))
        let g = tan(Double.pi * min(patch.cutoffHz, sampleRate * 0.45) / sampleRate)
        let k = 2 - 1.9 * min(max(patch.resonance, 0), 1)
        let a1 = 1 / (1 + g * (g + k))
        let gain = 0.25 * patch.volume
        for i in 0..<count { out[i] = 0 }
        for v in voices.indices where !voices[v].isSilent {
            var voice = voices[v]
            let step = voice.frequency / sampleRate
            for i in 0..<count {
                if voice.gate {
                    voice.level = min(1, voice.level + attackStep)
                } else {
                    voice.level *= releaseFactor
                }
                var sample = Self.oscillator(patch.wave, phase: voice.phase, step: step)
                voice.phase += step
                if voice.phase >= 1 { voice.phase -= 1 }
                // Low-pass filter.
                let v3 = sample - voice.low
                let v1 = a1 * voice.band + g * a1 * v3
                let v2 = voice.low + g * v1
                voice.band = 2 * v1 - voice.band
                voice.low = 2 * v2 - voice.low
                sample = v2
                out[i] += Float(sample * voice.level * gain)
            }
            if voice.isSilent { voice.level = 0; voice.low = 0; voice.band = 0 }
            voices[v] = voice
        }
        for i in 0..<count { out[i] = tanhf(out[i]) }
    }

    /// One sample of the wave. Saw and square are smoothed at their jumps (PolyBLEP), so high
    /// notes don't fold back into harsh, out-of-tune whistles.
    static func oscillator(_ wave: SynthWave, phase t: Double, step dt: Double) -> Double {
        switch wave {
        case .sine:
            return sin(2 * .pi * t)
        case .triangle:
            return 1 - 4 * abs(t - 0.5)
        case .saw:
            return 2 * t - 1 - polyBLEP(t, dt)
        case .square:
            var s = t < 0.5 ? 1.0 : -1.0
            s += polyBLEP(t, dt)
            s -= polyBLEP((t + 0.5).truncatingRemainder(dividingBy: 1), dt)
            return s
        }
    }

    static func polyBLEP(_ t: Double, _ dt: Double) -> Double {
        if t < dt {
            let x = t / dt
            return x + x - x * x - 1
        } else if t > 1 - dt {
            let x = (t - 1) / dt
            return x * x + x + x + 1
        }
        return 0
    }
}

/// Which note each key plays: GarageBand's Musical Typing layout. The home row is the white keys
/// from C, the row above the black keys, so it looks like a piano lying on the keyboard. Keys are
/// read by position (key code), so a French or German keyboard plays the same shape.
public enum MusicalTyping {
    public struct Key: Sendable {
        public let code: UInt16
        /// What's printed on a US keyboard, for the labels on screen.
        public let letter: String
        /// Semitones above the current octave's C.
        public let semitone: Int
    }

    public static let keys: [Key] = [
        Key(code: 0, letter: "A", semitone: 0), Key(code: 13, letter: "W", semitone: 1),
        Key(code: 1, letter: "S", semitone: 2), Key(code: 14, letter: "E", semitone: 3),
        Key(code: 2, letter: "D", semitone: 4), Key(code: 3, letter: "F", semitone: 5),
        Key(code: 17, letter: "T", semitone: 6), Key(code: 5, letter: "G", semitone: 7),
        Key(code: 16, letter: "Y", semitone: 8), Key(code: 4, letter: "H", semitone: 9),
        Key(code: 32, letter: "U", semitone: 10), Key(code: 38, letter: "J", semitone: 11),
        Key(code: 40, letter: "K", semitone: 12), Key(code: 31, letter: "O", semitone: 13),
        Key(code: 37, letter: "L", semitone: 14), Key(code: 35, letter: "P", semitone: 15),
        Key(code: 41, letter: ";", semitone: 16), Key(code: 39, letter: "'", semitone: 17),
    ]
    /// Z and X move down and up an octave.
    public static let octaveDownCode: UInt16 = 6
    public static let octaveUpCode: UInt16 = 7
    public static let octaves = 1...7

    public static func note(forCode code: UInt16, octave: Int) -> Int? {
        keys.first { $0.code == code }.map { (octave + 1) * 12 + $0.semitone }
    }

    /// The drum pads on the home row's first four keys: A S D F.
    public static func drum(forCode code: UInt16) -> DrumSound? {
        switch code {
        case 0: .kick
        case 1: .snare
        case 2: .hat
        case 3: .clap
        default: nil
        }
    }
}
