import AVFoundation
import CoreMedia
import Speech

/// Turns sound into words with Apple's on-device model (macOS 26 and later). Nothing leaves the Mac.
@available(macOS 26.0, *)
final class SpeechEngine: Sendable {
    enum Failure: Error { case unsupported }

    private let analyzer: SpeechAnalyzer
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private let converter: SoundConverter
    private let reader: Task<Void, Never>

    /// The closest language the model knows to the one asked for.
    static func locale(for locale: Locale) async -> Locale? {
        await SpeechTranscriber.supportedLocale(equivalentTo: locale)
    }

    static func transcriber(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
    }

    /// What's still to download for the language, or nil when it's ready. Asking also reserves the
    /// language for Peeko: a model another app installed says "supported" until then.
    static func download(for locale: Locale) async throws -> AssetInstallationRequest? {
        try await AssetInventory.assetInstallationRequest(supporting: [transcriber(locale)])
    }

    init(locale: Locale, heard: @escaping @Sendable (String, Bool) -> Void, ended: @escaping @Sendable () -> Void) async throws {
        let transcriber = Self.transcriber(locale)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { throw Failure.unsupported }
        converter = SoundConverter(to: format)
        let (stream, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
        self.input = input
        analyzer = SpeechAnalyzer(modules: [transcriber])
        reader = Task {
            do {
                for try await result in transcriber.results { heard(String(result.text.characters), result.isFinal) }
            } catch {}
            ended()
        }
        try await analyzer.start(inputSequence: stream)
    }

    /// Called on an audio queue, one at a time.
    func feed(_ samples: [Float], rate: Double) {
        if let buffer = converter.convert(samples, rate: rate) { input.yield(AnalyzerInput(buffer: buffer)) }
    }

    /// Works out what's left, then stops.
    func finish() async {
        input.finish()
        try? await analyzer.finalizeAndFinishThroughEndOfInput()
        await reader.value
    }
}

/// Mono sound at any rate to the format the speech model wants. Only touched from one audio queue.
final class SoundConverter: @unchecked Sendable {
    private let target: AVAudioFormat
    private var converter: AVAudioConverter?

    init(to target: AVAudioFormat) { self.target = target }

    func convert(_ samples: [Float], rate: Double) -> AVAudioPCMBuffer? {
        if converter?.inputFormat.sampleRate != rate {
            converter = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1).flatMap { AVAudioConverter(from: $0, to: target) }
        }
        guard !samples.isEmpty, let converter,
              let source = AVAudioPCMBuffer(pcmFormat: converter.inputFormat, frameCapacity: AVAudioFrameCount(samples.count)),
              let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(Double(samples.count) * target.sampleRate / rate) + 64)
        else { return nil }
        source.frameLength = source.frameCapacity
        samples.withUnsafeBufferPointer { source.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = source
        let status = converter.convert(to: output, error: nil) { _, state in
            defer { pending = nil }
            state.pointee = pending == nil ? .noDataNow : .haveData
            return pending
        }
        return status == .error || output.frameLength == 0 ? nil : output
    }
}
