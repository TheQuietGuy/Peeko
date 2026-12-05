import Foundation
import Testing
@testable import NotchKit

@Suite("Apple's Dynamic Island hardware")
struct HardwareIslandTests {
    @Test func onlyTheBuiltInScreenCanHaveIt() {
        #expect(!HardwareIsland.detect(builtIn: false, model: "Mac99,1", topInset: 38, hasSideAreas: false, override: true))
    }

    @Test func aNotchWithAreasEitherSideIsANotch() {
        #expect(!HardwareIsland.detect(builtIn: true, model: "Mac15,6", topInset: 32, hasSideAreas: true, override: nil))
    }

    @Test func aTopInsetWithoutSideAreasIsAHolePunch() {
        #expect(HardwareIsland.detect(builtIn: true, model: "Mac99,1", topInset: 38, hasSideAreas: false, override: nil))
    }

    @Test func aPlainScreenIsNotAnIsland() {
        #expect(!HardwareIsland.detect(builtIn: true, model: "MacBookAir10,1", topInset: 0, hasSideAreas: false, override: nil))
    }

    @Test func theOverrideWinsOnTheBuiltInScreen() {
        #expect(HardwareIsland.detect(builtIn: true, model: "Mac15,6", topInset: 32, hasSideAreas: true, override: true))
        #expect(!HardwareIsland.detect(builtIn: true, model: "Mac99,1", topInset: 38, hasSideAreas: false, override: false))
    }

    @Test func theModelIsReadable() {
        #expect(!HardwareIsland.model.isEmpty)
    }
}

@MainActor
@Suite("Pill below Apple's island")
struct SystemIslandLayoutTests {
    private let island = ScreenMetrics(
        size: CGSize(width: 1512, height: 982),
        notch: CGRect(x: 666, y: 0, width: 180, height: 38),
        menuBarHeight: 38,
        systemIsland: true
    )

    @Test func theSystemsIslandIsNeverTakenForANotch() {
        #expect(island.notch == nil)
    }

    @Test func itAlwaysGetsThePillEvenWithTheNotchStyleChosen() {
        var look = NotchAppearance.standard
        look.externalStyle = .notch
        #expect(LayoutEngine(screen: island, appearance: look).isPill)
    }

    @Test func thePillFloatsBelowTheMenuBar() {
        let engine = LayoutEngine(screen: island, appearance: .standard)
        for presentation: IslandPresentation in [.compact(primary: .timer, secondary: nil), .nook(.home)] {
            let layout = engine.layout(for: presentation, homeHasMedia: false, hovering: false)
            #expect(layout.pill.minY >= island.menuBarHeight + IslandMetrics.pillTop, "\(presentation)")
        }
    }

    @Test func theHoverSpotLeavesTheIslandAlone() {
        let engine = LayoutEngine(screen: island, appearance: .standard)
        #expect(engine.notchHoverRect.minY == island.menuBarHeight)
        #expect(engine.notchHoverRect.height > 0)
    }

    @Test func otherScreensAreUnchanged() {
        let external = ScreenMetrics(size: CGSize(width: 1920, height: 1080), notch: nil, menuBarHeight: 25)
        var pill = NotchAppearance.standard
        pill.externalStyle = .pill
        let layout = LayoutEngine(screen: external, appearance: pill)
            .layout(for: .compact(primary: .timer, secondary: nil), homeHasMedia: false, hovering: false)
        #expect(layout.pill.minY == IslandMetrics.pillTop)
        #expect(LayoutEngine(screen: external, appearance: pill).notchHoverRect.minY == 0)
    }
}

@Suite("Animation clock")
struct AnimationClockTests {
    let start = Date(timeIntervalSinceReferenceDate: 1000)

    @Test func thirtyFramesASecondThenItStops() {
        let frames = AnimationClock.frames(from: start, to: start.addingTimeInterval(2))
        #expect(frames.count == 61)
        #expect(frames.first == start)
        #expect(frames.last == start.addingTimeInterval(2))
        #expect(abs(frames[1].timeIntervalSince(frames[0]) - 1.0 / 30) < 0.0001)
    }

    @Test func aFinishedSpanIsOneFrame() {
        #expect(AnimationClock.frames(from: start, to: start) == [start])
        #expect(AnimationClock.frames(from: start, to: start.addingTimeInterval(-3)) == [start])
    }

    @Test func aBrokenTimestampCannotQueueHoursOfFrames() {
        let frames = AnimationClock.frames(from: start, to: start.addingTimeInterval(3600))
        #expect(frames.count == Int(AnimationClock.longest * AnimationClock.fps) + 1)
    }

    @Test func theSweepFillsAtTheSongsPace() {
        let half = LyricSweep.progress(seconds: 4, elapsed: 0, rate: 1, playing: true, shownAt: start, at: start.addingTimeInterval(2))
        #expect(abs(half - 0.5) < 0.001)
        let fast = LyricSweep.progress(seconds: 4, elapsed: 0, rate: 2, playing: true, shownAt: start, at: start.addingTimeInterval(1))
        #expect(abs(fast - 0.5) < 0.001)
        #expect(LyricSweep.progress(seconds: 4, elapsed: -1, rate: 1, playing: true, shownAt: start, at: start) == 0, "not sung yet")
        #expect(LyricSweep.progress(seconds: 4, elapsed: 1, rate: 1, playing: false, shownAt: start, at: start.addingTimeInterval(9)) == 0.25, "paused stays put")
        #expect(LyricSweep.progress(seconds: 0, elapsed: 0, rate: 1, playing: true, shownAt: start, at: start) == 1)
    }

    @Test func theSweepEndsWhenTheLineIsSung() {
        #expect(LyricSweep.end(seconds: 4, elapsed: 1, rate: 1, shownAt: start) == start.addingTimeInterval(3))
        #expect(LyricSweep.end(seconds: 4, elapsed: -1, rate: 2, shownAt: start) == start.addingTimeInterval(2.5))
        #expect(LyricSweep.end(seconds: 4, elapsed: 9, rate: 1, shownAt: start) == start)
    }
}
