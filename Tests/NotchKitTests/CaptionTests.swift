import AVFoundation
import Foundation
import Testing
@testable import NotchKit

@Suite("Transcript")
struct TranscriptTests {
    @Test func guessesAreReplacedAndFinishedLinesKept() {
        var transcript = Transcript()
        transcript.hear("the quick", isFinal: false)
        transcript.hear("the quick brown", isFinal: false)
        #expect(transcript.text == "the quick brown")
        transcript.hear(" The quick brown fox. ", isFinal: true)
        #expect(transcript.guess.isEmpty)
        #expect(transcript.lines.map(\.text) == ["The quick brown fox."])
        transcript.hear("  ", isFinal: true)
        #expect(transcript.lines.count == 1, "silence isn't a line")
        transcript.hear("and then", isFinal: false)
        transcript.settle()
        #expect(transcript.lines.last?.text == "and then")
    }

    @Test func captionKeepsTheLastWholeWords() {
        var transcript = Transcript()
        transcript.hear("one two three four", isFinal: true)
        transcript.hear("five six", isFinal: false)
        #expect(transcript.caption(limit: 100) == "one two three four five six")
        #expect(transcript.caption(limit: 12) == "five six")
        #expect(Transcript().caption(limit: 10) == "")
    }
}

/// Speaks a sentence into a file and checks the captions read it back. Needs Apple's English model,
/// so it runs only when PEEKO_SPEECH is set.
@Suite("Speech engine", .enabled(if: ProcessInfo.processInfo.environment["PEEKO_SPEECH"] != nil))
struct SpeechEngineTests {
    final class Heard: @unchecked Sendable {
        let lock = NSLock()
        var transcript = Transcript()
        var guesses = 0
        func add(_ text: String, _ isFinal: Bool) {
            lock.withLock { transcript.hear(text, isFinal: isFinal); if !isFinal { guesses += 1 } }
        }
    }

    private func speech() throws -> (samples: [Float], rate: Double) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("peeko-\(UUID()).aiff")
        defer { try? FileManager.default.removeItem(at: url) }
        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["-o", url.path, "The meeting starts on Friday. Please bring the green folder."]
        try say.run(); say.waitUntilExit()
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        return (samples, file.processingFormat.sampleRate)
    }

    @MainActor @Test func startsStopsAndStartsAgain() async throws {
        guard #available(macOS 26.0, *) else { return }
        let (samples, rate) = try speech()
        let captions = LiveCaptions()
        captions.language = "en_US"
        // As it arrives from the Mac: a little at a time, then silence.
        captions.testSound = { feed in
            for start in stride(from: 0, to: samples.count, by: 1024) { feed(Array(samples[start..<min(start + 1024, samples.count)]), rate) }
            feed([Float](repeating: 0, count: Int(rate) * 2), rate)
        }
        func wait(_ done: () -> Bool) async throws { for _ in 0..<100 where !done() { try await Task.sleep(for: .milliseconds(100)) } }
        captions.start()
        // Off and on again before it's ready: only one may be left, and it must keep going.
        captions.stop()
        captions.start()
        try await wait { captions.transcript.text.lowercased().contains("green folder") }
        #expect(captions.transcript.text.lowercased().contains("friday"))
        #expect(captions.state == .listening)
        captions.source = .microphone
        captions.source = .mac
        captions.clear()
        try await wait { captions.state == .listening && !captions.transcript.isEmpty }
        try await Task.sleep(for: .seconds(1))
        #expect(captions.state == .listening, "the old engine's end didn't stop the new one")
        captions.stop()
        try await Task.sleep(for: .seconds(1))
        #expect(captions.state == .off && !captions.transcript.isEmpty)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("peeko-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try String(contentsOf: captions.save(to: folder), encoding: .utf8) == captions.transcript.text)
    }

    @Test func readsSpeechBack() async throws {
        guard #available(macOS 26.0, *) else { return }
        let (samples, rate) = try speech()
        let locale = try #require(await SpeechEngine.locale(for: Locale(identifier: "en_US")))
        let missing = try await SpeechEngine.download(for: locale)
        try #require(missing == nil, "the model isn't on this Mac")
        let heard = Heard()
        let engine = try await SpeechEngine(locale: locale, heard: { heard.add($0, $1) }, ended: {})
        for start in stride(from: 0, to: samples.count, by: 1024) {
            engine.feed(Array(samples[start..<min(start + 1024, samples.count)]), rate: rate)
        }
        await engine.finish()
        let text = heard.transcript.text.lowercased()
        print("HEARD:", heard.transcript.text, "guesses:", heard.guesses)
        #expect(text.contains("friday") && text.contains("green folder"))
    }
}
