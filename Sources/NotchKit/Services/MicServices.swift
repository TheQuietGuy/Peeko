import AVFoundation
import Observation

/// The chromatic tuner: listens to the microphone only while the Tuner is open, a few hundred
/// milliseconds at a time, and keeps nothing.
@MainActor
@Observable
public final class TunerListener {
    /// The note heard and how many cents off it is; nil while it hears nothing clear.
    public private(set) var reading: (note: Int, cents: Double, hz: Double)?
    public private(set) var denied = false
    @ObservationIgnored private var engine: AVAudioEngine?
    /// Still wanted once macOS has asked for the microphone: the Tuner may have closed meanwhile.
    @ObservationIgnored private var wanted = false

    public init() {}

    public var isListening: Bool { engine != nil }

    public func start() {
        guard engine == nil else { return }
        wanted = true
        Task {
            guard await MicAccess.request() else { denied = true; return }
            denied = false
            if wanted { begin() }
        }
    }

    private func begin() {
        guard engine == nil else { return }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return }
        Self.listen(to: input, format: format) { [weak self] hz in
            Task { @MainActor [weak self] in
                guard let self, self.engine != nil else { return }
                self.reading = hz.map { hz in
                    let near = PitchDetector.nearest(hz)
                    return (near.note, near.cents, hz)
                }
            }
        }
        do {
            try engine.start()
            self.engine = engine
        } catch {
            input.removeTap(onBus: 0)
        }
    }

    /// Built outside the main actor: the tap runs on an audio thread, and Swift 6 would stop the
    /// app if it were main-actor code.
    nonisolated private static func listen(to input: AVAudioInputNode, format: AVAudioFormat,
                                           heard: @escaping @Sendable (Double?) -> Void) {
        let window = SampleWindow(size: 4096)
        let rate = format.sampleRate
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            guard let channel = buffer.floatChannelData?[0],
                  let samples = window.push(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))) else { return }
            heard(PitchDetector.frequency(samples, sampleRate: rate))
        }
    }

    public func stop() {
        wanted = false
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        reading = nil
    }
}

/// The latest `size` samples from the microphone, handed out whole every time it fills.
final class SampleWindow: @unchecked Sendable {
    private var samples: [Float] = []
    private let size: Int
    init(size: Int) { self.size = size; samples.reserveCapacity(size * 2) }

    func push(_ chunk: UnsafeBufferPointer<Float>) -> [Float]? {
        samples.append(contentsOf: chunk)
        guard samples.count >= size else { return nil }
        let window = Array(samples.suffix(size))
        samples.removeAll(keepingCapacity: true)
        return window
    }
}

/// Quick voice memos: click to record, click to stop. Each one is saved to Music › Peeko Memos
/// and put in the file tray, ready to drag into a message.
@MainActor
@Observable
public final class VoiceMemoRecorder {
    public private(set) var isRecording = false
    public private(set) var startedAt: Date?
    public private(set) var denied = false
    /// 0…1, for the little level meter while recording.
    public var level: Double { recorder.map { $0.updateMeters(); return Double(pow(10, $0.averagePower(forChannel: 0) / 40)) } ?? 0 }
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored let folder: URL

    public init(folder: URL? = nil) {
        self.folder = folder ?? FileManager.default.urls(for: .musicDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Peeko Memos", isDirectory: true)
    }

    public func start() async {
        guard recorder == nil else { return }
        guard await MicAccess.request() else { denied = true; return }
        denied = false
        // A second press while macOS was asking may have started one already.
        guard recorder == nil else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(Self.fileName(for: Date()))
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ])
            recorder.isMeteringEnabled = true
            guard recorder.record() else { return }
            self.recorder = recorder
            isRecording = true
            startedAt = Date()
        } catch {
            isRecording = false
        }
    }

    /// Stops and returns the saved file.
    @discardableResult
    public func stop() -> URL? {
        guard let recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        isRecording = false
        startedAt = nil
        return recorder.url
    }

    /// "Memo 2026-12-19 at 14.05.33.m4a": sorts by time and never collides within a second.
    nonisolated static func fileName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Memo \(formatter.string(from: date)).m4a"
    }
}

enum MicAccess {
    /// Asks once; macOS remembers the answer.
    static func request() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }
}
