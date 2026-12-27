import AVFoundation
import Observation

/// Live Captions: what the Mac plays, or what the microphone hears, as words in the notch. The
/// sound and the words stay on this Mac, and the transcript is gone when Peeko quits unless you
/// save it.
@MainActor
@Observable
public final class LiveCaptions {
    public enum Source: String, CaseIterable, Sendable {
        case mac, microphone
        var title: String { self == .mac ? String(localized: "Mac sound") : String(localized: "Microphone") }
        var symbol: String { self == .mac ? "speaker.wave.2.fill" : "mic.fill" }
    }

    public enum State: Equatable, Sendable {
        case off, starting, listening
        /// The language's model isn't on this Mac yet.
        case needsDownload
        case downloading
        case failed(String)
    }

    public private(set) var state = State.off
    public private(set) var transcript = Transcript()
    /// Nothing has been heard for a while since starting: maybe nothing plays, maybe macOS says no.
    public private(set) var hearsNothing = false
    public private(set) var summary: String?
    public private(set) var isSummarizing = false
    public var source = Source.mac { didSet { if source != oldValue { restart() } } }
    /// A language code, or empty for the Mac's own language.
    public var language = "" { didSet { if language != oldValue { restart() } } }

    /// Turned off by itself after this long without a word: listening keeps the Mac busy.
    static let quietLimit: TimeInterval = 10 * 60

    @ObservationIgnored private var tap: SystemAudioTap?
    @ObservationIgnored private var mic: AVAudioEngine?
    /// A `SpeechEngine`, which only exists from macOS 26.
    @ObservationIgnored private var engine: (any Sendable)?
    /// Starting and stopping take turns, so a quick off-and-on can't leave two listeners.
    @ObservationIgnored private var turn: Task<Void, Never>?
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var lastHeard = Date()
    @ObservationIgnored private var wanted = false
    /// Which start this is: an engine that reports its end after a restart mustn't stop the new one.
    @ObservationIgnored private var session = 0
    @ObservationIgnored private var summing: Task<Void, Never>?

    public init() {}

    public static var isSupported: Bool {
        if #available(macOS 26.0, *) { true } else { false }
    }

    public var isOn: Bool { state == .listening || state == .starting }

    public func toggle() { isOn ? stop() : start() }

    public func start() {
        guard !wanted else { return }
        wanted = true
        state = .starting
        take { await $0.begin(downloading: false) }
    }

    /// Fetches Apple's model for the language, then starts.
    public func download() {
        guard !wanted else { return }
        wanted = true
        state = .downloading
        take { await $0.begin(downloading: true) }
    }

    public func stop() {
        guard wanted else { return }
        wanted = false
        state = .off
        take { await $0.end() }
    }

    public func clear() {
        transcript = Transcript()
        summing?.cancel()
        isSummarizing = false
        summary = nil
    }

    private func restart() {
        // A question about the old language's model no longer applies.
        guard wanted else { state = .off; return }
        stop()
        start()
    }

    private func take(_ step: @escaping @MainActor (LiveCaptions) async -> Void) {
        let before = turn
        turn = Task { [weak self] in
            await before?.value
            if let self { await step(self) }
        }
    }

    private func begin(downloading: Bool) async {
        guard wanted, engine == nil else { return }
        guard #available(macOS 26.0, *) else { return fail(String(localized: "Live Captions needs macOS 26.")) }
        let chosen = language.isEmpty ? Locale.current : Locale(identifier: language)
        guard let locale = await SpeechEngine.locale(for: chosen) else {
            return fail(String(localized: "This Mac can't caption that language yet."))
        }
        do {
            if let missing = try await SpeechEngine.download(for: locale) {
                guard downloading else {
                    wanted = false
                    state = .needsDownload
                    return
                }
                try await missing.downloadAndInstall()
            }
            session += 1
            let id = session
            let engine = try await SpeechEngine(locale: locale) { [weak self] text, isFinal in
                // In order: a task per word could arrive shuffled.
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.heard(text, isFinal: isFinal) } }
            } ended: { [weak self] in
                DispatchQueue.main.async { MainActor.assumeIsolated { if self?.session == id { self?.stop() } } }
            }
            self.engine = engine
            // Switched off while the model loaded: `end` is next in line and tidies up.
            guard wanted else { return }
            if source == .microphone, await !MicAccess.request() {
                return fail(String(localized: "Peeko isn't allowed to use the microphone. Turn it on in System Settings › Privacy."))
            }
            guard wanted else { return }
            guard listen({ engine.feed($0, rate: $1) }) else {
                return fail(String(localized: "Couldn't listen to this Mac's sound."))
            }
            state = .listening
            lastHeard = Date()
            hearsNothing = false
            keepWatch()
        } catch {
            fail(String(localized: "Captions couldn't start. Check your internet connection if the language is new, and try again."))
        }
    }

    private func listen(_ sound: @escaping @Sendable ([Float], Double) -> Void) -> Bool {
        #if DEBUG
        if let testSound { testSound(sound); return true }
        #endif
        if source == .mac {
            let tap = SystemAudioTap()
            tap.onSound = sound
            self.tap = tap
            return tap.start()
        }
        let mic = AVAudioEngine()
        let format = mic.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }
        Self.hearMicrophone(mic.inputNode, format: format, sound)
        self.mic = mic
        return (try? mic.start()) != nil
    }

    /// Outside the main actor: the tap runs on an audio thread.
    nonisolated private static func hearMicrophone(_ input: AVAudioInputNode, format: AVAudioFormat,
                                                   _ sound: @escaping @Sendable ([Float], Double) -> Void) {
        let rate = format.sampleRate
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            sound(Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))), rate)
        }
    }

    private func heard(_ text: String, isFinal: Bool) {
        transcript.hear(text, isFinal: isFinal)
        lastHeard = Date()
        if hearsNothing { hearsNothing = false }
    }

    /// Follows the Mac to another output (AirPods, a display) and stops after a long silence.
    private func keepWatch() {
        watch?.cancel()
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2), tolerance: .seconds(0.5))
                guard !Task.isCancelled, let self else { return }
                let quiet = Date().timeIntervalSince(self.lastHeard)
                if quiet > Self.quietLimit { return self.stop() }
                let nothing = quiet > 12 && self.transcript.isEmpty
                if self.hearsNothing != nothing { self.hearsNothing = nothing }
                if let tap = self.tap, tap.outputDevice != AudioHW.defaultOutputDevice() { return self.restart() }
                // A microphone that was unplugged stops its engine.
                if let mic = self.mic, !mic.isRunning { return self.restart() }
            }
        }
    }

    private func fail(_ message: String) {
        wanted = false
        state = .failed(message)
        take { await $0.end() }
    }

    private func end() async {
        session += 1
        watch?.cancel()
        // The sound first, so nothing is fed to a finished engine.
        tap?.stop()
        tap = nil
        mic?.inputNode.removeTap(onBus: 0)
        mic?.stop()
        mic = nil
        if #available(macOS 26.0, *), let engine = engine as? SpeechEngine {
            self.engine = nil
            await engine.finish()
        }
        transcript.settle()
    }

    /// The key points of what was said, from Apple's on-device model.
    public func summarize() {
        guard !isSummarizing, !transcript.isEmpty else { return }
        isSummarizing = true
        let text = transcript.text
        summing = Task {
            let points = await OnDeviceAI.summary(of: text)
            guard !Task.isCancelled else { return }
            summary = points ?? String(localized: "Apple's model couldn't summarise this. Try again in a moment.")
            isSummarizing = false
        }
    }

    /// Closes the summary, back to the words.
    public func closeSummary() { summary = nil }

    /// Saves the transcript (and its summary) as a text file.
    func save(to folder: URL, now: Date = Date()) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = folder.appendingPathComponent("Transcript \(format.string(from: now)).txt")
        let text = [summary, transcript.text].compactMap { $0 }.joined(separator: "\n\n---\n\n")
        try Data(text.utf8).write(to: url, options: .atomic)
        return url
    }

    #if DEBUG
    /// Tests feed their own sound instead of listening to the Mac.
    @ObservationIgnored var testSound: ((@escaping @Sendable ([Float], Double) -> Void) -> Void)?

    /// For renders and tests: as if this had been heard.
    func pretend(_ transcript: Transcript, state: State = .listening) {
        self.transcript = transcript
        self.state = state
    }
    #endif
}
