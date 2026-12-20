import AVFoundation
import CoreMIDI
import Observation
import os

/// Plays the studio (`Groovebox`) through the Mac's output, with echo and room from Apple's own
/// effects. Runs only while it's being played, and stops a few seconds after the notch closes.
/// Presses reach the audio thread through a lock that thread only ever *tries*, so it never
/// waits on the main thread; what it played comes back the same way, for the screen.
@MainActor
@Observable
public final class StudioEngine {
    /// What the main thread (and MIDI) hands the audio thread, and what comes back.
    struct Shared {
        var settings = StudioSettings()
        var keys: [SynthNoteEvent] = []
        var hits: [DrumSound] = []
        var panic = false
        // Written by the audio thread.
        var step = 0
        var scope = [Float](repeating: 0, count: StudioEngine.scopeSize)
        var scopeWrite = 0
    }

    /// Samples kept for the screen: enough for the visualizer's FFT.
    nonisolated static let scopeSize = 2048

    public var settings = StudioSettings() {
        didSet { let settings = settings; shared.withLock { $0.settings = settings } }
    }
    /// 0 to 1.
    public var echo = 0.25 { didSet { applyEffects() } }
    public var space = 0.3 { didSet { applyEffects() } }
    /// Keys and pads down right now, so the screen can light them.
    public private(set) var down: Set<Int> = []

    @ObservationIgnored private let shared = OSAllocatedUnfairLock(initialState: Shared())
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var delay: AVAudioUnitDelay?
    @ObservationIgnored private var reverb: AVAudioUnitReverb?
    @ObservationIgnored private var configObserver: NSObjectProtocol?
    @ObservationIgnored private var stopTask: Task<Void, Never>?
    @ObservationIgnored private var midiClient = MIDIClientRef()
    @ObservationIgnored private var midiPort = MIDIPortRef()

    public init() {}

    /// The output's rate while the engine runs, for measuring what it played.
    @ObservationIgnored public private(set) var sampleRate: Double?

    public var isRunning: Bool { engine?.isRunning == true }

    public func start() {
        stopTask?.cancel()
        stopTask = nil
        guard engine == nil else { return }
        let engine = AVAudioEngine()
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard let mono = AVAudioFormat(standardFormatWithSampleRate: rate > 0 ? rate : 48000, channels: 1) else { return }
        let source = Self.makeSource(format: mono, shared: shared)
        let delay = AVAudioUnitDelay(), reverb = AVAudioUnitReverb()
        delay.feedback = 35
        delay.lowPassCutoff = 6000
        delay.delayTime = 0.28
        reverb.loadFactoryPreset(.mediumHall)
        engine.attach(source)
        engine.attach(delay)
        engine.attach(reverb)
        engine.connect(source, to: delay, format: mono)
        engine.connect(delay, to: reverb, format: mono)
        engine.connect(reverb, to: engine.mainMixerNode, format: nil)
        self.delay = delay
        self.reverb = reverb
        applyEffects()
        do {
            try engine.start()
        } catch {
            return
        }
        self.engine = engine
        sampleRate = mono.sampleRate
        // Switching to AirPods stops the engine: build it again on the new output, after the
        // notification returns (never tear an engine down inside its own callback).
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.teardown()
                self.start()
            }
        }
        startMIDI()
    }

    /// Built outside the main actor: Swift 6 would otherwise treat the render block as main-actor
    /// code and stop the app when the audio thread calls it.
    nonisolated private static func makeSource(format: AVAudioFormat, shared: OSAllocatedUnfairLock<Shared>) -> AVAudioSourceNode {
        let box = AudioThreadBox(Groovebox(sampleRate: format.sampleRate))
        shared.withLock { state in
            state.keys.reserveCapacity(64)
            state.hits.reserveCapacity(16)
        }
        return AVAudioSourceNode(format: format) { _, _, frames, buffers -> OSStatus in
            let count = Int(frames)
            shared.withLockIfAvailable { state in
                if box.groove.settings != state.settings { box.groove.settings = state.settings }
                if state.panic { box.groove.releaseAll(); state.panic = false }
                for key in state.keys { box.groove.key(key) }
                for hit in state.hits { box.groove.hit(hit) }
                state.keys.removeAll(keepingCapacity: true)
                state.hits.removeAll(keepingCapacity: true)
            }
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            guard let out = list.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            box.groove.render(into: out, count: count)
            for buffer in list.dropFirst() {
                buffer.mData?.copyMemory(from: out, byteCount: count * MemoryLayout<Float>.size)
            }
            shared.withLockIfAvailable { state in
                state.step = box.groove.step
                var write = state.scopeWrite
                for i in 0..<count {
                    state.scope[write] = out[i]
                    write = (write + 1) % StudioEngine.scopeSize
                }
                state.scopeWrite = write
            }
            return noErr
        }
    }

    /// The step about to play and the last `scopeSize` samples, oldest first.
    public func snapshot() -> (step: Int, samples: [Float]) {
        shared.withLock { state in
            (state.step, Array(state.scope[state.scopeWrite...] + state.scope[..<state.scopeWrite]))
        }
    }

    /// Lets held notes ring out, then turns everything off so a closed studio costs nothing.
    /// A playing drum loop or metronome is stopped too: sound you can't see is a surprise.
    public func stopSoon() {
        releaseAll()
        settings.drumsPlaying = false
        settings.metronome = false
        stopTask?.cancel()
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.teardown()
        }
    }

    private func teardown() {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        engine?.stop()
        engine = nil
        stopMIDI()
        shared.withLock { $0.keys.removeAll(); $0.hits.removeAll(); $0.panic = false }
    }

    public func noteOn(_ note: Int) {
        guard !down.contains(note) else { return }
        down.insert(note)
        send { $0.keys.append(SynthNoteEvent(note: note, on: true)) }
    }

    public func noteOff(_ note: Int) {
        guard down.remove(note) != nil else { return }
        send { $0.keys.append(SynthNoteEvent(note: note, on: false)) }
    }

    public func hit(_ sound: DrumSound) { send { $0.hits.append(sound) } }

    public func releaseAll() {
        down.removeAll()
        shared.withLock { $0.panic = true; $0.keys.removeAll() }
    }

    private func send(_ change: @Sendable (inout Shared) -> Void) {
        start()
        shared.withLock { state in
            // shortcut: a full queue drops the press; 64 is far more than one buffer ever sees.
            guard state.keys.count < 64, state.hits.count < 16 else { return }
            change(&state)
        }
    }

    private func applyEffects() {
        delay?.wetDryMix = Float(echo * 45)
        reverb?.wetDryMix = Float(space * 60)
    }

    // MARK: MIDI

    /// Any connected MIDI keyboard plays the synth. No permission needed.
    private func startMIDI() {
        guard midiClient == 0 else { return }
        guard MIDIClientCreateWithBlock("Peeko" as CFString, &midiClient, nil) == noErr else { return }
        let shared = shared
        let status = MIDIInputPortCreateWithProtocol(midiClient, "Peeko in" as CFString, ._1_0, &midiPort) { list, _ in
            for packet in list.unsafeSequence() {
                let words = MIDIEventPacket.WordCollection(packet)
                for word in words {
                    // A MIDI 1.0 channel voice message: type 2, then status, note, velocity.
                    guard word >> 28 == 0x2 else { continue }
                    let status = (word >> 16) & 0xF0, note = Int((word >> 8) & 0x7F), velocity = word & 0x7F
                    let on: Bool
                    switch status {
                    case 0x90: on = velocity > 0
                    case 0x80: on = false
                    default: continue
                    }
                    shared.withLock { state in
                        if state.keys.count < 64 { state.keys.append(SynthNoteEvent(note: note, on: on)) }
                    }
                }
            }
        }
        guard status == noErr else { return }
        for index in 0..<MIDIGetNumberOfSources() {
            MIDIPortConnectSource(midiPort, MIDIGetSource(index), nil)
        }
    }

    private func stopMIDI() {
        if midiPort != 0 { MIDIPortDispose(midiPort); midiPort = 0 }
        if midiClient != 0 { MIDIClientDispose(midiClient); midiClient = 0 }
    }
}

/// Holds the groovebox for the audio thread, the only thread that touches it once it starts.
private final class AudioThreadBox: @unchecked Sendable {
    var groove: Groovebox
    init(_ groove: Groovebox) { self.groove = groove }
}
