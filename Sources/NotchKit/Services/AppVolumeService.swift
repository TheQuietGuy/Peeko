import AppKit
import CoreAudio
import Observation

/// The volume of each app, for the App Volume panel. An app at 100 % is never touched; a tap
/// exists only while an app is turned down, and goes the moment it's back at 100 %. Volumes last
/// until Peeko quits, when every app plays as usual again.
@MainActor
@Observable
public final class AppVolumeService {
    /// Apps playing sound, the ones turned down, and any that went quiet while the panel is open.
    public private(set) var apps: [AppSound] = []
    public private(set) var volumes: [String: AppVolume] = [:]
    /// Turned down, but nothing has been heard for a while: probably no permission.
    public private(set) var unheard: Set<String> = []
    /// macOS wouldn't let this app be changed on this output. Its sound plays as usual.
    public private(set) var refused: Set<String> = []

    @ObservationIgnored private var taps: [String: Tapped] = [:]
    @ObservationIgnored private var isOpen = false
    @ObservationIgnored private var output: Output
    @ObservationIgnored private var listeners: [AudioHW.Listener] = []
    @ObservationIgnored private var rateListener: AudioHW.Listener?
    @ObservationIgnored private var ticking: Task<Void, Never>?
    @ObservationIgnored private let source: @MainActor () -> [AppSound]
    @ObservationIgnored private let currentOutput: @MainActor () -> Output
    @ObservationIgnored private let makeTap: @MainActor (Float) -> any AppVolumeTapping

    private struct Tapped {
        var tap: any AppVolumeTapping
        var processes: [AudioObjectID]
        var started: Date
    }

    struct Output: Equatable {
        var device: AudioDeviceID
        var rate: Double
    }

    /// An app quiet for this long lets the speakers sleep; its next sound wakes the tap.
    static let restAfter: TimeInterval = 30
    /// Playing this long without a sound heard means Peeko probably isn't allowed to.
    static let unheardAfter: TimeInterval = 4

    public static var isSupported: Bool { AppVolumeTap.isSupported }

    public convenience init() {
        self.init(source: Self.playingApps, output: Self.defaultOutput, makeTap: { AppVolumeTap(gain: $0) })
    }

    init(
        source: @escaping @MainActor () -> [AppSound],
        output: @escaping @MainActor () -> Output,
        makeTap: @escaping @MainActor (Float) -> any AppVolumeTapping
    ) {
        self.source = source
        currentOutput = output
        self.makeTap = makeTap
        self.output = output()
    }

    public func volume(of id: String) -> AppVolume { volumes[id] ?? .full }

    // MARK: The panel

    public func panelOpened() {
        guard !isOpen else { return }
        isOpen = true
        refresh()
    }

    public func panelClosed() {
        isOpen = false
        refresh()
    }

    public func setVolume(_ volume: AppVolume, of id: String) {
        refused.remove(id)
        volumes[id] = volume.isFull ? nil : volume
        sync()
    }

    public func toggleMute(_ id: String) {
        var volume = volume(of: id)
        volume.isMuted = volume.shown > 0
        // Unmuting an app dragged down to nothing has to make it heard.
        if !volume.isMuted, volume.level == 0 { volume.level = 1 }
        setVolume(volume, of: id)
    }

    /// Every app back to its own sound, now.
    public func stop() {
        isOpen = false
        volumes = [:]
        unheard = []
        refused = []
        apps = []
        sync()
    }

    // MARK: Taps

    /// Reads which apps have sound. Every second while the panel is open; otherwise only while
    /// an app is turned down.
    func refresh(now: Date = Date()) {
        let found = AppSound.merged(source())
        let listed = isOpen ? Set(apps.map(\.id)) : []
        let shown = found.filter { $0.isPlaying || volumes[$0.id] != nil || listed.contains($0.id) }
        if shown != apps { apps = shown }
        for tapped in taps.values where tapped.tap.hasHeardSound && !tapped.tap.isResting && tapped.tap.quietTime > Self.restAfter {
            tapped.tap.rest()
        }
        for (id, tapped) in taps where !tapped.tap.isRunning { refuse(id) }
        sync(now: now)
        let silent = Set(apps.filter { app in
            guard app.isPlaying, let tapped = taps[app.id] else { return false }
            return !tapped.tap.hasHeardSound && now.timeIntervalSince(tapped.started) > Self.unheardAfter
        }.map(\.id))
        if silent != unheard { unheard = silent }
    }

    /// The Mac switched outputs, or the output changed its sample rate. The old taps go first, so
    /// nothing is held back while the new ones are made.
    func outputChanged() {
        let new = currentOutput()
        guard new != output else { return }
        output = new
        taps.values.forEach { $0.tap.stop() }
        taps = [:]
        refused = []
        rateListener?.remove()
        rateListener = nil
        sync()
    }

    /// Makes the taps match the volumes: one for each app that's turned down, none for the rest.
    private func sync(now: Date = Date()) {
        // Nothing listens while no app is turned down, so the output may have changed unseen.
        if taps.isEmpty { output = currentOutput() }
        let running = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
        for (id, tapped) in taps where volumes[id] == nil || running[id]?.processes != tapped.processes {
            tapped.tap.stop()
            taps[id] = nil
        }
        for (id, volume) in volumes {
            if let tapped = taps[id] {
                tapped.tap.gain = volume.gain
            } else if let app = running[id] {
                let tap = makeTap(volume.gain)
                if tap.start(processes: app.processes, output: output.device) {
                    taps[id] = Tapped(tap: tap, processes: app.processes, started: now)
                } else {
                    refuse(id)
                }
            }
        }
        listen()
    }

    /// Shows what's true: the app is at full volume, and Peeko can't change that here.
    private func refuse(_ id: String) {
        taps[id] = nil
        volumes[id] = nil
        refused.insert(id)
    }

    private func listen() {
        let isNeeded = isOpen || !volumes.isEmpty
        if isNeeded, listeners.isEmpty {
            listeners = [
                AudioHW.listen(AudioHW.system, AudioHW.address(kAudioHardwarePropertyDefaultOutputDevice)) { [weak self] in self?.outputChanged() },
                AudioHW.listen(AudioHW.system, AudioHW.address(kAudioHardwarePropertyProcessObjectList)) { [weak self] in self?.refresh() },
            ].compactMap { $0 }
        } else if !isNeeded {
            listeners.forEach { $0.remove() }
            listeners = []
        }
        if taps.isEmpty {
            rateListener?.remove()
            rateListener = nil
        } else if rateListener == nil {
            rateListener = AudioHW.listen(output.device, AudioHW.address(kAudioDevicePropertyNominalSampleRate)) { [weak self] in self?.outputChanged() }
        }
        guard isNeeded else {
            ticking?.cancel()
            ticking = nil
            return
        }
        guard ticking == nil else { return }
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(self?.isOpen == true ? 1 : 10))
                guard !Task.isCancelled, let self else { return }
                self.refresh()
            }
        }
    }

    // MARK: The Mac

    private static func defaultOutput() -> Output {
        let device = AudioHW.defaultOutputDevice()
        return Output(device: device, rate: AudioHW.value(device, AudioHW.address(kAudioDevicePropertyNominalSampleRate), default: 0))
    }

    /// Every app that has opened the Mac's sound, playing or paused. Peeko and background
    /// services are left out.
    private static func playingApps() -> [AppSound] {
        let own = ProcessInfo.processInfo.processIdentifier
        return AudioHW.objects(AudioHW.system, AudioHW.address(kAudioHardwarePropertyProcessObjectList)).compactMap { process in
            let pid: pid_t = AudioHW.value(process, AudioHW.address(kAudioProcessPropertyPID), default: 0)
            guard pid > 0, pid != own,
                  let app = CallMonitor.app(forProcess: pid, bundleIdentifier: AudioHW.string(process, AudioHW.address(kAudioProcessPropertyBundleID))),
                  app.processIdentifier != own else { return nil }
            let running: UInt32 = AudioHW.value(process, AudioHW.address(kAudioProcessPropertyIsRunningOutput), default: 0)
            return AppSound(
                id: app.bundleIdentifier ?? "pid.\(app.processIdentifier)",
                name: app.localizedName ?? "App",
                pid: app.processIdentifier,
                processes: [process],
                isPlaying: running != 0
            )
        }
    }
}
