import Foundation

/// The studio's four tools.
public enum StudioMode: String, CaseIterable, Sendable {
    case synth, drums, tuner, metronome

    public var title: String {
        switch self {
        case .synth: "Synth"
        case .drums: "Drums"
        case .tuner: "Tuner"
        case .metronome: "Metronome"
        }
    }

    /// The synth and drums play from the keyboard, so the notch takes it while they show.
    public var usesKeyboard: Bool { self == .synth || self == .drums }
}

/// What the studio's knobs and switches are set to, copied to the audio thread whole.
public struct StudioSettings: Equatable, Sendable {
    public var patch = SynthPatch()
    public var pattern = DrumPattern()
    public var bpm = 110.0
    public var drumsPlaying = false
    public var metronome = false
    /// Held keys play one at a time, up and around, on every sixteenth.
    public var arpeggiator = false
    /// Snaps every key to this key's scale, so nothing sounds wrong ("Jam along").
    public var scaleLock: MusicKey?
    public var drumVolume = 0.8
    public init() {}
}

/// The studio's sound, all on one clock: the synth, the drums and their 16-step pattern, the
/// metronome and the arpeggiator. A value type that allocates nothing while rendering, so it
/// runs on the audio thread. Steps land on the exact sample, not whenever a timer fires.
public struct Groovebox: Sendable {
    public var settings = StudioSettings() {
        didSet { synth.patch = settings.patch }
    }
    public private(set) var synth: SynthCore
    private var drums: DrumKit
    let sampleRate: Double
    /// Samples until the next sixteenth.
    private var untilStep = 0.0
    /// The sixteenth that plays next, 0–15.
    public private(set) var step = 0
    private var clockRunning = false
    /// Keys held while the arpeggiator is on, in the order pressed. Room for 16 set up front.
    private var held: [Int] = []
    /// The arpeggio's last note in `held`; it starts from the lowest.
    private var arpIndex = -1
    private var arpNote: Int?
    /// Keys as pressed mapped to the note that sounds (after scale lock), so letting go of a key
    /// stops the right note even if the lock changed meanwhile.
    private var sounding: [Int: Int] = [:]

    public init(sampleRate: Double) {
        self.sampleRate = max(sampleRate, 8000)
        synth = SynthCore(sampleRate: self.sampleRate)
        drums = DrumKit(sampleRate: self.sampleRate)
        held.reserveCapacity(16)
        sounding.reserveCapacity(32)
    }

    var samplesPerStep: Double { sampleRate * 60 / max(settings.bpm, 30) / 4 }

    public mutating func key(_ event: SynthNoteEvent) {
        if settings.arpeggiator {
            if event.on {
                // Kept low to high, so the arpeggio climbs without sorting on the audio thread.
                if !held.contains(event.note), held.count < 16 {
                    held.insert(event.note, at: held.firstIndex { $0 > event.note } ?? held.count)
                }
            } else {
                held.removeAll { $0 == event.note }
                if held.isEmpty {
                    arpIndex = -1
                    if let note = arpNote { synth.handle(SynthNoteEvent(note: note, on: false)); arpNote = nil }
                }
            }
            return
        }
        if event.on {
            let note = settings.scaleLock?.snap(event.note) ?? event.note
            sounding[event.note] = note
            synth.handle(SynthNoteEvent(note: note, on: true))
        } else {
            synth.handle(SynthNoteEvent(note: sounding.removeValue(forKey: event.note) ?? event.note, on: false))
        }
    }

    public mutating func hit(_ sound: DrumSound) { drums.hit(sound) }

    public mutating func releaseAll() {
        synth.releaseAll()
        held.removeAll(keepingCapacity: true)
        sounding.removeAll(keepingCapacity: true)
        arpNote = nil
        arpIndex = -1
    }

    private var wantsClock: Bool {
        settings.drumsPlaying || settings.metronome || (settings.arpeggiator && !held.isEmpty)
    }

    /// Fills `count` mono samples.
    public mutating func render(into out: UnsafeMutablePointer<Float>, count: Int) {
        if !wantsClock {
            clockRunning = false
        } else if !clockRunning {
            // Starting: the first step plays at once, from the top of the bar.
            clockRunning = true
            untilStep = 0
            step = 0
        }
        if !settings.arpeggiator, let note = arpNote {
            synth.handle(SynthNoteEvent(note: note, on: false))
            arpNote = nil
            held.removeAll(keepingCapacity: true)
        }
        var done = 0
        while done < count {
            var chunk = count - done
            if clockRunning {
                if untilStep <= 0 {
                    playStep()
                    untilStep += samplesPerStep
                }
                chunk = min(chunk, max(1, Int(untilStep.rounded(.up))))
                untilStep -= Double(chunk)
            }
            let start = out + done
            synth.render(into: start, count: chunk)
            drums.render(into: start, count: chunk, volume: Float(settings.drumVolume))
            done += chunk
        }
        for i in 0..<count { out[i] = max(-1, min(1, out[i])) }
    }

    private mutating func playStep() {
        if settings.drumsPlaying {
            for sound in DrumSound.allCases where settings.pattern.isOn(sound, step: step) { drums.hit(sound) }
        }
        if settings.metronome, step % 4 == 0 { drums.click(accent: step == 0) }
        if settings.arpeggiator, !held.isEmpty {
            if let note = arpNote { synth.handle(SynthNoteEvent(note: note, on: false)) }
            arpIndex = (arpIndex + 1) % held.count
            let note = settings.scaleLock?.snap(held[arpIndex]) ?? held[arpIndex]
            synth.handle(SynthNoteEvent(note: note, on: true))
            arpNote = note
        }
        step = (step + 1) % 16
    }
}
