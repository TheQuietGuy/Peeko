import AVFoundation
import Foundation
import SwiftUI
import Testing
@testable import NotchKit

@MainActor
@Suite("Neon Fun features")
struct NeonFunFeatureTests {
    @Test func runnerJumpsOnlyFromTheFloorAndScores() {
        var game = NeonRunner(seed: 7)
        game.jump()
        game.step(0.05)
        #expect(game.y > 0)
        let height = game.y
        game.jump()  // no double jump
        game.step(0.01)
        #expect(game.y < height + 4)
        for _ in 0..<20 { game.step(0.05) }
        #expect(game.score >= 9)
    }

    @Test func runnerEndsWhenItHitsABlock() {
        var game = NeonRunner(seed: 3)
        // Never jumping: the first block reaches the runner within a few seconds.
        for _ in 0..<200 where !game.isOver { game.step(0.05) }
        #expect(game.isOver)
        let score = game.score
        game.step(0.05)
        #expect(game.score == score)  // frozen once over
    }

    @Test func badgesComeFromTheLog() {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7))!
        var log = FocusLog()
        #expect(FocusBadge.earned(log, on: today, calendar: calendar).isEmpty)
        for back in 0..<3 { log.add(minutes: 50, on: calendar.date(byAdding: .day, value: -back, to: today)!, calendar: calendar) }
        #expect(FocusBadge.earned(log, on: today, calendar: calendar) == [.firstFocus, .threeDays])
        log.add(minutes: 100, on: today, calendar: calendar)
        #expect(FocusBadge.earned(log, on: today, calendar: calendar).contains(.twoHourDay))
        #expect(log.week(ending: today, calendar: calendar) == [0, 0, 0, 0, 50, 50, 150])
    }

    @Test func noiseStaysInRange() {
        for kind in [FocusSoundKind.brown, .pink] {
            var noise = NoiseShaper(kind: kind)
            let samples = (0..<48_000).map { _ in noise.next() }
            #expect(samples.allSatisfy { abs($0) <= 1.2 })
            #expect(samples.contains { abs($0) > 0.01 })
        }
    }

    /// The audio thread calls the render block: it must not belong to the main actor, or the app
    /// stops the moment a focus session starts.
    @Test @MainActor func focusSoundPlaysOffTheMainThread() async throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512)
        let source = FocusSound.source(.brown, format: format)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try engine.start()
        nonisolated(unsafe) let rendering = engine
        let loudest: Float = await withCheckedContinuation { done in
            DispatchQueue.global().async {
                let buffer = AVAudioPCMBuffer(pcmFormat: rendering.manualRenderingFormat, frameCapacity: 512)!
                var peak: Float = 0
                for _ in 0..<20 where (try? rendering.renderOffline(512, to: buffer)) == .success {
                    for frame in 0..<Int(buffer.frameLength) { peak = max(peak, abs(buffer.floatChannelData![0][frame])) }
                }
                done.resume(returning: peak)
            }
        }
        #expect(loudest > 0.001)
    }

    @Test func pipShowsHowTheMacIsDoing() {
        let now = Date()
        func mood(hovering: Bool = false, hot: Bool = false, low: Bool = false, hour: Int = 14) -> Pip.Mood {
            Pip.mood(hovering: hovering, celebratedAt: nil, now: now, hour: hour, secondsSinceInput: 0, hot: hot, batteryLow: low)
        }
        #expect(mood(hot: true) == .hot)
        #expect(mood(low: true) == .drowsy)
        #expect(mood(hot: true, low: true) == .hot)
        #expect(mood(hovering: true, hot: true) == .curious)
        #expect(mood(hot: true, hour: 3) == .asleep)
    }

    @Test func smallPiecesBehave() {
        #expect(AccessoryBattery(product: "Magic Mouse", percent: 45)?.percent == 45)
        #expect(AccessoryBattery(product: nil, percent: 45) == nil)
        #expect(AccessoryBattery(product: "Keyboard", percent: 255) == nil)
        #expect([0.0, 0.3, 0.6, 0.9, 1.0].map(FocusBloom.stage) == [0, 1, 2, 3, 3])
        #expect(ConfettiBurst.position(4, at: 0) == .zero)
        #expect(ThemeFonts.loaded)
        for theme in NotchTheme.allCases {
            #expect(theme.nsFont(size: 12, weight: .bold).familyName == theme.fontFamily)
        }
        #expect(Set(LauncherItem.allCases.map(\.key)).count == LauncherItem.allCases.count)
    }
}
