import AppKit
import CoreAudio
import Foundation
import SwiftUI
import Testing
@testable import NotchKit

@Suite("App volume rules")
struct AppVolumeRuleTests {
    @Test func fullVolumeIsLeftAlone() {
        #expect(AppVolume.full.isFull && AppVolume.full.gain == 1)
        #expect(AppVolume.dragged(to: 0.98).isFull, "the last few percent snap to full")
        #expect(!AppVolume.dragged(to: 0.95).isFull)
        #expect(!AppVolume(level: 1, isMuted: true).isFull)
    }

    @Test func gainFollowsTheSliderAndNeverBoosts() {
        #expect(AppVolume(level: 0.5).gain == 0.25)
        #expect(AppVolume(level: 0.5, isMuted: true).gain == 0)
        #expect(AppVolume(level: 7).gain == 1)
        #expect(AppVolume(level: -1).gain == 0)
        #expect(AppVolume(level: .nan).isFull, "a bad number never silences an app")
    }

    @Test func aBrowsersHelpersAreOneApp() {
        let merged = AppSound.merged([
            AppSound(id: "b", name: "Zebra", pid: 9, processes: [90], isPlaying: false),
            AppSound(id: "a", name: "browser", pid: 1, processes: [12], isPlaying: false),
            AppSound(id: "a", name: "browser", pid: 1, processes: [11], isPlaying: true),
        ])
        #expect(merged.map(\.id) == ["a", "b"])
        #expect(merged[0].processes == [11, 12] && merged[0].isPlaying)
    }

    /// Runs the mixer on real buffers and returns what the speakers get.
    private func mix(_ samples: [Float], channels: UInt32, outputs: UInt32, frames: Int, from: Float, to: Float) -> (heard: Bool, out: [Float]) {
        var input = samples, output = [Float](repeating: 9, count: frames * Int(outputs))
        let heard = input.withUnsafeMutableBytes { source in
            output.withUnsafeMutableBytes { target in
                VolumeMixer.copy(
                    AudioBuffer(mNumberChannels: channels, mDataByteSize: UInt32(source.count), mData: source.baseAddress),
                    to: AudioBuffer(mNumberChannels: outputs, mDataByteSize: UInt32(target.count), mData: target.baseAddress),
                    from: from, to: to
                )
            }
        }
        return (heard, output)
    }

    @Test func mixerScalesRampsAndMatchesChannels() {
        #expect(mix([1, -1, 0.5, -0.5], channels: 2, outputs: 2, frames: 2, from: 0.25, to: 0.25).out == [0.25, -0.25, 0.125, -0.125])
        #expect(mix([1, 1, 1, 1], channels: 1, outputs: 1, frames: 4, from: 0, to: 1).out == [0.25, 0.5, 0.75, 1], "no jump, so no click")
        #expect(mix([0.5, 1], channels: 1, outputs: 2, frames: 2, from: 1, to: 1).out == [0.5, 0.5, 1, 1], "mono reaches both ears")
        #expect(mix([0.5, 1, 0.25, 0], channels: 2, outputs: 1, frames: 2, from: 1, to: 1).out == [0.5, 0.25])
    }

    @Test func mixerKnowsSilenceFromSoundTurnedDown() {
        #expect(mix([0.1, 0.1], channels: 1, outputs: 1, frames: 2, from: 0, to: 0).heard, "a muted app still counts as heard")
        #expect(!mix([0, 0], channels: 1, outputs: 1, frames: 2, from: 1, to: 1).heard, "no permission sounds like this")
        #expect(!VolumeMixer.copy(AudioBuffer(), to: AudioBuffer(), from: 1, to: 1))
    }
}

@MainActor
private final class FakeTap: AppVolumeTapping {
    var gain: Float
    var hasHeardSound = true
    var quietTime: TimeInterval = 0
    var isResting = false
    var isRunning = false
    var succeeds = true
    var started: [(processes: [AudioObjectID], output: AudioDeviceID)] = []

    init(gain: Float) { self.gain = gain }

    func start(processes: [AudioObjectID], output: AudioDeviceID) -> Bool {
        started.append((processes, output))
        isRunning = succeeds
        return succeeds
    }
    func rest() { isResting = true }
    func stop() { isRunning = false }
}

/// A Mac with two apps playing, whose taps are only counted.
@MainActor
private final class FakeMac {
    var sounds = [
        AppSound(id: "music", name: "Music", pid: 1, processes: [10], isPlaying: true),
        AppSound(id: "web", name: "Web", pid: 2, processes: [20], isPlaying: true),
    ]
    var output = AppVolumeService.Output(device: 100, rate: 48000)
    var taps: [FakeTap] = []
    var allowsTaps = true
    var running: [FakeTap] { taps.filter(\.isRunning) }

    lazy var service = AppVolumeService(source: { self.sounds }, output: { self.output }, makeTap: { gain in
        let tap = FakeTap(gain: gain)
        tap.succeeds = self.allowsTaps
        self.taps.append(tap)
        return tap
    })
}

@MainActor
@Suite("App volume taps")
struct AppVolumeServiceTests {
    private let mac = FakeMac()
    private var service: AppVolumeService { mac.service }

    private func open() -> AppVolumeService {
        service.panelOpened()
        return service
    }

    @Test func onlyAnAppThatsTurnedDownIsTapped() {
        let service = open()
        #expect(service.apps.map(\.id) == ["music", "web"])
        #expect(mac.taps.isEmpty, "looking at the panel touches nothing")
        service.setVolume(.full, of: "web")
        #expect(mac.taps.isEmpty)
        service.setVolume(AppVolume(level: 0.5), of: "music")
        #expect(mac.running.count == 1)
        #expect(mac.taps[0].started.map(\.processes) == [[10]] && mac.taps[0].started.map(\.output) == [100])
        service.setVolume(AppVolume(level: 0.2), of: "music")
        #expect(mac.taps.count == 1 && mac.taps[0].gain == Float(0.2 * 0.2), "a drag changes the tap, not makes another")
        service.setVolume(.full, of: "music")
        #expect(mac.running.isEmpty, "back at 100 % the tap is gone")
        service.stop()
    }

    @Test func muteAndUnmute() {
        let service = open()
        service.setVolume(AppVolume(level: 0.5), of: "web")
        service.toggleMute("web")
        #expect(mac.taps[0].gain == 0 && service.volume(of: "web").shown == 0)
        service.toggleMute("web")
        #expect(service.volume(of: "web") == AppVolume(level: 0.5), "the level comes back")
        service.setVolume(.dragged(to: 0), of: "web")
        service.toggleMute("web")
        #expect(service.volume(of: "web").isFull && mac.running.isEmpty, "an app dragged to nothing is heard again")
        service.stop()
    }

    @Test func quittingStopsEveryTap() {
        let service = open()
        service.setVolume(AppVolume(level: 0.5), of: "music")
        service.toggleMute("web")
        #expect(mac.running.count == 2)
        service.stop()
        #expect(mac.running.isEmpty && service.volumes.isEmpty)
    }

    @Test func quittingPeekoStopsEveryTap() {
        let defaults = UserDefaults(suiteName: "NotchTests-\(UUID().uuidString)")!
        let model = IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil, defaults: nil),
                                notes: NotesStore(defaults: defaults), appVolumes: service)
        open().toggleMute("web")
        #expect(mac.running.count == 1)
        model.stopServices()
        #expect(mac.running.isEmpty)
    }

    @Test func aNewOutputDropsTheOldTapFirst() {
        let service = open()
        service.setVolume(AppVolume(level: 0.5), of: "music")
        let old = mac.taps[0]
        mac.output = .init(device: 200, rate: 48000)
        service.outputChanged()
        #expect(!old.isRunning)
        #expect(mac.running.count == 1 && mac.running[0].started[0].output == 200)
        #expect(service.volume(of: "music").level == 0.5)
        mac.output.rate = 24000
        service.outputChanged()
        #expect(mac.running.count == 1 && mac.taps.count == 3, "a call changes the headset's rate: start over")
        service.outputChanged()
        #expect(mac.taps.count == 3, "nothing changed, nothing to do")
        service.stop()
    }

    @Test func anOutputThatRefusesShowsFullVolume() {
        let service = open()
        service.setVolume(AppVolume(level: 0.5), of: "music")
        mac.allowsTaps = false
        mac.output.device = 200
        service.outputChanged()
        #expect(mac.running.isEmpty)
        #expect(service.volume(of: "music").isFull && service.refused == ["music"], "the slider never claims what isn't so")
        mac.allowsTaps = true
        service.setVolume(AppVolume(level: 0.5), of: "music")
        #expect(service.refused.isEmpty && mac.running.count == 1)
        service.stop()
    }

    @Test func aTapThatDiesLaterShowsFullVolume() {
        let service = open()
        service.setVolume(AppVolume(level: 0.5), of: "music")
        mac.taps[0].stop()
        service.refresh()
        #expect(service.volume(of: "music").isFull && service.refused == ["music"])
        #expect(mac.taps.count == 1, "it isn't tried over and over")
        service.stop()
    }

    @Test func followsTheAppAsItQuitsAndReturns() {
        let service = open()
        service.setVolume(AppVolume(level: 0.5), of: "web")
        mac.sounds[1].processes = [20, 21]
        service.refresh()
        #expect(!mac.taps[0].isRunning && mac.running.map { $0.started[0].processes } == [[20, 21]], "a new helper joins")
        let web = mac.sounds.remove(at: 1)
        service.refresh()
        #expect(mac.running.isEmpty && service.apps.map(\.id) == ["music"])
        mac.sounds.append(web)
        service.refresh()
        #expect(mac.running.count == 1, "opened again, it's still turned down")
        service.stop()
    }

    @Test func aPausedAppLetsTheMacSleep() {
        let service = open()
        service.setVolume(AppVolume(level: 0.5), of: "music")
        mac.taps[0].quietTime = AppVolumeService.restAfter - 1
        service.refresh()
        #expect(!mac.taps[0].isResting)
        mac.taps[0].quietTime = AppVolumeService.restAfter + 1
        service.refresh()
        #expect(mac.taps[0].isResting && mac.taps[0].isRunning)
        service.stop()
    }

    @Test func saysSoWhenPeekoCantHear() {
        let service = open()
        service.setVolume(AppVolume(level: 0.5), of: "music")
        mac.taps[0].hasHeardSound = false
        service.refresh()
        #expect(service.unheard.isEmpty, "give it a moment")
        service.refresh(now: Date().addingTimeInterval(AppVolumeService.unheardAfter + 1))
        #expect(service.unheard == ["music"])
        mac.taps[0].hasHeardSound = true
        service.refresh()
        #expect(service.unheard.isEmpty)
        service.stop()
    }

    @Test func listsWhatMattersAndKeepsRowsStill() {
        let service = open()
        mac.sounds[0].isPlaying = false
        service.refresh()
        #expect(service.apps.map(\.id) == ["music", "web"], "a paused app keeps its row while you look")
        service.panelClosed()
        #expect(service.apps.map(\.id) == ["web"])
        service.stop()
    }

    @Test func opensFromTheGrid() {
        let defaults = UserDefaults(suiteName: "NotchTests-\(UUID().uuidString)")!
        let model = IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil, defaults: nil),
                                notes: NotesStore(defaults: defaults), appVolumes: service)
        #expect(model.launcherItems.contains(.appVolume) == AppVolumeService.isSupported)
        model.open(.appVolume)
        #expect((model.presentation == .nook(.appVolume)) == AppVolumeService.isSupported)
        #expect(LauncherItem.forTab(.appVolume, stopwatch: false) == .appVolume)
        model.collapse()
    }

    /// The panel in every theme, when PERCH_SNAPSHOT_DIR is set.
    @Test(arguments: NotchTheme.allCases) func snapshots(theme: NotchTheme) throws {
        guard let folder = ProcessInfo.processInfo.environment["PERCH_SNAPSHOT_DIR"].map({ URL(fileURLWithPath: $0, isDirectory: true) }) else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Real icons, from apps every Mac is running.
        let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier ?? 0
        mac.sounds = [
            AppSound(id: "music", name: "Music", pid: finder, processes: [10], isPlaying: true),
            AppSound(id: "safari", name: "Safari Technology Preview", pid: 0, processes: [20], isPlaying: true),
            AppSound(id: "zoom", name: "zoom.us", pid: 0, processes: [30], isPlaying: true),
        ]
        let defaults = UserDefaults(suiteName: "snap-\(UUID().uuidString)")!
        let model = IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil, defaults: nil),
                                notes: NotesStore(defaults: defaults), appVolumes: service)
        model.screen = .sample
        model.settings.appearance.theme = theme
        let display = DisplayContext()
        display.id = model.activeDisplayID
        display.metrics = .sample
        func shot(_ name: String) throws {
            let layout = model.layout(onDisplay: display.id, metrics: display.metrics)
            let view = ZStack(alignment: .topLeading) {
                Color(red: 0.4, green: 0.45, blue: 0.6)
                IslandRootView(model: model, display: display)
            }
            .frame(width: layout.canvasSize.width, height: layout.canvasSize.height)
            .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let tiff = try #require(renderer.nsImage?.tiffRepresentation)
            let png = try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
            try png.write(to: folder.appendingPathComponent("volume-\(theme.rawValue)-\(name).png"))
        }
        model.open(.appVolume)
        service.panelOpened()
        service.setVolume(AppVolume(level: 0.45), of: "music")
        mac.taps.last?.hasHeardSound = false
        service.toggleMute("safari")
        service.refresh(now: Date().addingTimeInterval(10))
        try shot("apps")
        mac.sounds = []
        service.stop()
        service.panelOpened()
        try shot("empty")
        service.stop()
        model.collapse()
    }
}
