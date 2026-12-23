import AVFoundation

/// Soft noise while a Pomodoro runs, made on the fly, so there are no sound files to ship. Brown
/// noise is deep, like a distant waterfall; pink is lighter, like steady rain. Stops the moment
/// the session ends or pauses.
public enum FocusSoundKind: String, CaseIterable, Sendable, Codable {
    case off, brown, pink

    public var title: String {
        switch self {
        case .off: "Off"
        case .brown: "Brown Noise"
        case .pink: "Pink Noise"
        }
    }
}

@MainActor
final class FocusSound {
    private var engine: AVAudioEngine?
    private(set) var playing: FocusSoundKind = .off
    private var configObserver: NSObjectProtocol?

    func play(_ kind: FocusSoundKind) {
        guard kind != playing else { return }
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        engine?.stop()
        engine = nil
        playing = kind
        guard kind != .off else { return }
        let engine = AVAudioEngine()
        let format = engine.outputNode.inputFormat(forBus: 0)
        // No output device (it can vanish mid-switch): connecting would stop the app.
        guard format.sampleRate > 0, format.channelCount > 0 else {
            playing = .off
            return
        }
        let source = Self.source(kind, format: format)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
            self.engine = engine
        } catch {
            playing = .off
            return
        }
        // Switching to AirPods stops the engine: start again on the new output, after the
        // notification returns.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.playing != .off else { return }
                let kind = self.playing
                self.play(.off)
                self.play(kind)
            }
        }
    }

    /// Built outside the main actor: Swift 6 would otherwise treat the render block as main-actor
    /// code and stop the app when the audio thread calls it.
    nonisolated static func source(_ kind: FocusSoundKind, format: AVAudioFormat) -> AVAudioSourceNode {
        var noise = NoiseShaper(kind: kind)
        return AVAudioSourceNode(format: format) { _, _, frames, buffers -> OSStatus in
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            for frame in 0..<Int(frames) {
                let sample = noise.next() * 0.18
                for buffer in list {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                }
            }
            return noErr
        }
    }
}

/// White noise shaped into brown (integrated, then leaky so it doesn't drift) or pink (Paul
/// Kellet's economy filter). Values stay within about -1…1.
struct NoiseShaper {
    let kind: FocusSoundKind
    private var state: (Float, Float, Float) = (0, 0, 0)
    private var seed: UInt32 = 22_222

    init(kind: FocusSoundKind) { self.kind = kind }

    mutating func next() -> Float {
        seed = seed &* 1_664_525 &+ 1_013_904_223
        let white = Float(seed >> 8) / Float(1 << 23) - 1
        switch kind {
        case .brown:
            state.0 = (state.0 + 0.02 * white) / 1.02
            return max(-1, min(1, state.0 * 3.5))
        case .pink:
            state.0 = 0.99765 * state.0 + white * 0.0990460
            state.1 = 0.96300 * state.1 + white * 0.2965164
            state.2 = 0.57000 * state.2 + white * 1.0526913
            return max(-1, min(1, (state.0 + state.1 + state.2 + white * 0.1848) * 0.25))
        case .off:
            return 0
        }
    }
}
