import Foundation
import Testing
@testable import NotchKit

@Suite("Studio sound")
struct StudioSoundTests {
    private func render(_ core: inout SynthCore, _ count: Int) -> [Float] {
        var out = [Float](repeating: 0, count: count)
        out.withUnsafeMutableBufferPointer { core.render(into: $0.baseAddress!, count: count) }
        return out
    }

    private func render(_ groove: inout Groovebox, _ count: Int) -> [Float] {
        var out = [Float](repeating: 0, count: count)
        out.withUnsafeMutableBufferPointer { groove.render(into: $0.baseAddress!, count: count) }
        return out
    }

    @Test func aKeyPlaysThenRingsOutToSilence() {
        var core = SynthCore(sampleRate: 48000)
        core.patch.release = 0.1
        core.handle(SynthNoteEvent(note: 69, on: true))
        let held = render(&core, 4800)
        #expect(held.map(abs).max()! > 0.05)
        #expect(held.allSatisfy { abs($0) <= 1 }, "soft-clipped, never past full scale")
        core.handle(SynthNoteEvent(note: 69, on: false))
        _ = render(&core, 48000)
        #expect(core.soundingNotes.isEmpty)
        #expect(render(&core, 512).allSatisfy { $0 == 0 })
    }

    @Test func aNinthNoteTakesTheOldestVoice() {
        var core = SynthCore(sampleRate: 48000)
        for note in 60..<69 { core.handle(SynthNoteEvent(note: note, on: true)) }
        #expect(core.soundingNotes.count == SynthCore.voiceCount)
        #expect(!core.soundingNotes.contains(60))
        #expect(core.soundingNotes.contains(68))
    }

    @Test func everyWaveStaysInRangeAtHighNotes() {
        for wave in SynthWave.allCases {
            var core = SynthCore(sampleRate: 44100)
            core.patch.wave = wave
            core.patch.cutoff = 1
            core.patch.resonance = 1
            for note in [96, 100, 103, 108] { core.handle(SynthNoteEvent(note: note, on: true)) }
            let out = render(&core, 8000)
            #expect(out.allSatisfy { $0.isFinite && abs($0) <= 1 }, "\(wave)")
        }
    }

    @Test func musicalTypingIsAPianoOnTheHomeRow() {
        #expect(SynthCore.frequency(of: 69) == 440)
        #expect(MusicalTyping.note(forCode: 0, octave: 4) == 60, "A is middle C")
        #expect(MusicalTyping.note(forCode: 13, octave: 4) == 61, "W is C sharp")
        #expect(MusicalTyping.note(forCode: 39, octave: 4) == 77, "the apostrophe is the F above")
        #expect(MusicalTyping.note(forCode: 12, octave: 4) == nil, "Q plays nothing")
        #expect(Set(MusicalTyping.keys.map(\.code)).count == MusicalTyping.keys.count)
    }

    @Test func drumsPlayOnTheStepTheyAreSetOn() {
        var groove = Groovebox(sampleRate: 48000)
        var settings = StudioSettings()
        settings.pattern.clear()
        settings.pattern.set(.kick, step: 0)
        settings.drumsPlaying = true
        settings.bpm = 120
        groove.settings = settings
        let perStep = Int(groove.samplesPerStep)
        #expect(perStep == 6000, "a sixteenth at 120 BPM is an eighth of a second")
        let first = render(&groove, perStep)
        #expect(first.prefix(2000).map(abs).max()! > 0.1, "the kick lands at once")
        #expect(groove.step == 1)
        _ = render(&groove, perStep * 15)
        #expect(groove.step == 0, "back round to the top of the bar")
    }

    @Test func theArpeggiatorClimbsThroughHeldKeys() {
        var groove = Groovebox(sampleRate: 48000)
        var settings = StudioSettings()
        settings.arpeggiator = true
        settings.bpm = 120
        // A short ring, so each step hears only its own note.
        settings.patch.release = 0.001
        groove.settings = settings
        for note in [67, 60, 64] { groove.key(SynthNoteEvent(note: note, on: true)) }
        var heard: [Int] = []
        for _ in 0..<4 {
            _ = render(&groove, Int(groove.samplesPerStep))
            heard.append(contentsOf: groove.synth.soundingNotes)
        }
        #expect(heard == [60, 64, 67, 60], "from the lowest, up and around")
        for note in [67, 60, 64] { groove.key(SynthNoteEvent(note: note, on: false)) }
        settings.arpeggiator = false
        groove.settings = settings
        _ = render(&groove, 48000 * 4)
        #expect(groove.synth.soundingNotes.isEmpty, "letting go stops it")
    }

    @Test func scaleLockMeansNoWrongNotes() {
        let cMajor = MusicKey(root: 0, minor: false)
        #expect(cMajor.snap(61) == 60)
        #expect(cMajor.snap(64) == 64)
        #expect((48...72).allSatisfy { cMajor.contains(cMajor.snap($0)) })
        let aMinor = MusicKey(root: 9, minor: true)
        #expect(aMinor.title == "A minor")
        #expect((48...72).allSatisfy { aMinor.contains(aMinor.snap($0)) })

        var groove = Groovebox(sampleRate: 48000)
        var settings = StudioSettings()
        settings.scaleLock = cMajor
        groove.settings = settings
        groove.key(SynthNoteEvent(note: 61, on: true))
        #expect(groove.synth.soundingNotes == [60])
        groove.key(SynthNoteEvent(note: 61, on: false))
        _ = render(&groove, 48000 * 4)
        #expect(groove.synth.soundingNotes.isEmpty, "the key let go stops the snapped note")
    }
}

@Suite("Music ears")
struct MusicEarsTests {
    @Test func beatsEveryHalfSecondRead120BPM() {
        var detector = BeatDetector()
        var beats = 0
        // 30 updates a second; a loud bass hit every 15 updates.
        for frame in 0..<300 {
            let hit = frame % 15 == 0
            let levels = hit ? [0.9, 0.8, 0.4, 0.3, 0.2, 0.2] : [0.15, 0.15, 0.2, 0.2, 0.15, 0.15]
            if detector.feed(levels, at: Double(frame) / 30) { beats += 1 }
        }
        #expect(beats >= 15)
        #expect(detector.bpm == 120)
    }

    @Test func steadyMusicHasNoBeats() {
        var detector = BeatDetector()
        var beats = 0
        for frame in 0..<200 where detector.feed([0.5, 0.5, 0.5, 0.5, 0.5, 0.5], at: Double(frame) / 30) { beats += 1 }
        #expect(beats == 0)
        #expect(detector.bpm == nil)
    }

    @Test func aMajorScaleReadsAsItsKey() {
        var detector = KeyDetector()
        // G major: G A B C D E F#, with G, B and D strongest.
        var chroma = [Double](repeating: 0.05, count: 12)
        for (pc, weight) in [(7, 1.0), (9, 0.5), (11, 0.8), (0, 0.5), (2, 0.9), (4, 0.5), (6, 0.4)] { chroma[pc] = weight }
        for _ in 0..<50 { detector.feed(chroma) }
        #expect(detector.estimate?.key == MusicKey(root: 7, minor: false))
    }

    @Test func theTunerHearsA440() {
        let rate = 48000.0
        let samples = (0..<4096).map { Float(sin(2 * .pi * 440 * Double($0) / rate)) * 0.5 }
        let hz = PitchDetector.frequency(samples, sampleRate: rate)
        #expect(hz.map { abs($0 - 440) < 1 } == true)
        let low = (0..<4096).map { Float(sin(2 * .pi * 82.41 * Double($0) / rate)) * 0.5 }
        #expect(PitchDetector.frequency(low, sampleRate: rate).map { abs($0 - 82.41) < 0.5 } == true, "a guitar's low E")
        #expect(PitchDetector.frequency([Float](repeating: 0, count: 4096), sampleRate: rate) == nil)
        let near = PitchDetector.nearest(446)
        #expect(near.note == 69)
        #expect(abs(near.cents - 23.4) < 0.5)
        #expect(NoteName.of(69) == "A4")
    }

    @Test func theWideBandsAreEachAtLeastOneBinWide() {
        let binWidth = 48000.0 / Double(SystemAudioTap.windowSize)
        #expect(FFTProcessor.wideBands.count == 32)
        #expect(FFTProcessor.wideBands.allSatisfy { $0.upperBound - $0.lowerBound >= binWidth })
        // A 1 kHz tone lights the band that holds 1 kHz and few others.
        let samples = (0..<2048).map { Float(sin(2 * .pi * 1000 * Double($0) / 48000)) * 0.5 }
        let levels = FFTProcessor.computeBands(samples: samples, bandRanges: FFTProcessor.wideBands, tilt: FFTProcessor.wideTilt)
        let loudest = levels.indices.max { levels[$0] < levels[$1] }!
        #expect(FFTProcessor.wideBands[loudest].contains(1000))
    }

    @Test func voiceMemosSortByTime() {
        var parts = DateComponents()
        parts.year = 2026; parts.month = 12; parts.day = 19; parts.hour = 14; parts.minute = 5; parts.second = 33
        let date = Calendar.current.date(from: parts)!
        #expect(VoiceMemoRecorder.fileName(for: date) == "Memo 2026-12-19 at 14.05.33.m4a")
    }
}

@MainActor
@Suite("Studio in the notch")
struct StudioModelTests {
    private func model() -> IslandModel {
        let defaults = UserDefaults(suiteName: "studio-\(UUID().uuidString)")!
        return IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil), notes: NotesStore(defaults: defaults))
    }

    @Test func hearingMusicFindsBeatsAndJamsInItsKey() {
        let model = model()
        var chroma = [Double](repeating: 0.05, count: 12)
        for pc in [9, 0, 4] { chroma[pc] = 1 } // A minor's A, C, E
        chroma[2] = 0.5; chroma[7] = 0.5; chroma[11] = 0.4; chroma[5] = 0.4
        let quiet = SystemAudioTap.Frame(bars: [0.2, 0.2, 0.2, 0.2, 0.2, 0.2], wide: Array(repeating: 0.2, count: 32), chroma: chroma)
        let hit = SystemAudioTap.Frame(bars: [0.95, 0.9, 0.5, 0.3, 0.2, 0.2], wide: Array(repeating: 0.6, count: 32), chroma: chroma)
        for frame in 0..<240 { model.hear(frame % 15 == 0 ? hit : quiet, at: Double(frame) / 30) }
        #expect(model.beatCount >= 10)
        #expect(model.songBPM == 120)
        #expect(model.songKey?.key == MusicKey(root: 9, minor: true))
        #expect(model.studio.settings.scaleLock == nil, "only jams when asked")
        model.jamAlong = true
        #expect(model.studio.settings.scaleLock == MusicKey(root: 9, minor: true))
        model.jamAlong = false
        #expect(model.studio.settings.scaleLock == nil)
        model.songChanged()
        #expect(model.songKey == nil && model.songBPM == nil, "a new song starts over")
    }

    @Test func pulseToTheBeatIsAskedFor() {
        let defaults = UserDefaults(suiteName: "pulse-\(UUID().uuidString)")!
        #expect(!SettingsStore(defaults: defaults).beatPulse, "off until turned on")
    }

    @Test func theStudioAndVisualizerOpenFromTheLauncher() {
        let model = model()
        model.open(.studio)
        #expect(model.presentation == .nook(.studio))
        model.open(.visualizer)
        #expect(model.presentation == .nook(.visualizer))
        #expect(model.listensForPage)
        #expect(LauncherItem.studio.shortcutLabel == "⌃⌥1")
        #expect(HotKeys.keyCode(LauncherItem.voiceMemo.key) != nil)
    }
}
