import AppKit
import Foundation
import Testing
@testable import NotchKit

/// Peeko does less when nobody would notice, and shows its tools by name.
@MainActor
@Suite("Lighter and simpler")
struct LighterTests {
    @Test func theListenerRestsAfterHalfAMinuteOfSilence() {
        func rests(_ heard: [(silent: Bool, at: TimeInterval)], retry: Bool = false) -> [Bool] {
            var watch = SilenceWatch()
            watch.isRetry = retry
            return heard.map { watch.isTooLong(silent: $0.silent, at: $0.at) }
        }
        // Any sound starts the count over.
        #expect(rests([(true, 0), (true, 29), (false, 29.5), (true, 31), (true, 60), (true, 61)]) == [false, false, false, false, false, true])
        // Checking again: three seconds are enough, and sound makes it a normal listen.
        #expect(rests([(true, 100), (true, 103)], retry: true) == [false, true])
        #expect(rests([(true, 100), (false, 101), (true, 102), (true, 110)], retry: true) == [false, false, false, false])
    }

    @Test func smallBarsShowEveryOtherUpdate() {
        let bars = AudioSpectrumAnalyzer(barCount: 1, publishEvery: 2)
        bars.update(levels: [1])
        #expect(bars.isCapturing && bars.bands == [0])
        bars.update(levels: [1])
        #expect(bars.bands[0] > 0.8, "both updates count")
    }

    @Test func aRenameIsNotADownload() {
        let known: [String: UInt64] = ["old.pdf": 1, "film.mp4.crdownload": 2]
        #expect(DownloadRules.arrived(["new.pdf": 1, "film.mp4.crdownload": 2], known: known).isEmpty)
        #expect(DownloadRules.arrived(["old.pdf": 1, "film.mp4": 2], known: known) == ["film.mp4"], "a browser's own rename at the end")
        #expect(DownloadRules.arrived(["old.pdf": 1, "a.zip": 3], known: known) == ["a.zip"])
    }

    @Test func bigGIFsAreShorter() {
        #expect(FileToolRunner.gifFrames(seconds: 90, fps: 12, bytesPerFrame: 480 * 270 * 4) == 360, "30 seconds")
        #expect(FileToolRunner.gifFrames(seconds: 90, fps: 24, bytesPerFrame: 800 * 1400 * 4) == 178)
        #expect(FileToolRunner.gifFrames(seconds: 0, fps: 24, bytesPerFrame: 0) == 1)
    }

    @Test func suggestsWhatSuitsEveryFile() {
        func suggested(_ names: String...) -> [FileTool] { FileTool.suggested(for: names.map { URL(fileURLWithPath: "/tmp/" + $0) }) }
        #expect(suggested("a.jpg") == [.convert, .compressImage, .removeBackground])
        #expect(suggested("a.mov") == [.convertVideo, .compressVideo, .trim])
        #expect(suggested("a.zip").first == .unzip)
        #expect(suggested("a.pdf", "b.pdf").first == .mergePDF)
        #expect(suggested("a.jpg", "b.xyz") == [.rename], "only what works on both")
        #expect(suggested().isEmpty)
    }

    /// Dot Matrix letters are wide: "Clipboard" and "Visualizer" used to be cut off.
    @MainActor @Test func everyToolNameFitsItsTile() {
        // The nook without its sides, the More button and the gaps, shared by eight, less the tile's own padding.
        let tile = (IslandMetrics.Nook.width - 40 - 40 - 7 * IslandMetrics.Nook.launcherGap) / 8 - 3
        for theme in NotchTheme.allCases {
            let font = theme.nsFont(size: LauncherBody.nameSizes.last!, weight: .medium)
            for item in LauncherItem.allCases {
                let width = (item.gridTitle as NSString).size(withAttributes: [.font: font]).width
                #expect(width <= tile, "\(item.gridTitle) in \(theme.rawValue)")
            }
        }
    }
}
