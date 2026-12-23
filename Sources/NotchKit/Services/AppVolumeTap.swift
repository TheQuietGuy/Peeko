import AudioToolbox
import CoreAudio
import Foundation
import os

/// What `AppVolumeService` needs from a tap, so its rules can be tested without sound.
@MainActor
protocol AppVolumeTapping: AnyObject {
    var gain: Float { get set }
    /// True once the app's sound has really arrived, which also proves macOS lets Peeko hear it.
    var hasHeardSound: Bool { get }
    /// Seconds since the app last made a sound.
    var quietTime: TimeInterval { get }
    var isResting: Bool { get }
    /// False once it's stopped, also when macOS refused to carry on; the app then plays as usual.
    var isRunning: Bool { get }
    func start(processes: [AudioObjectID], output: AudioDeviceID) -> Bool
    /// Waits for the app's next sound without keeping the speakers, or the Mac, awake.
    func rest()
    func stop()
}

/// Turns one app down: takes its sound from a Core Audio tap, plays it back quieter, and has
/// macOS hold back the original meanwhile. Only in memory; nothing is recorded, saved or sent.
///
/// The app's own sound has to come back at once whatever happens to Peeko, so:
/// - The tap is `mutedWhenTapped`: macOS holds the original back only while Peeko is reading it,
///   and lets go by itself when Peeko stops, quits, crashes or is killed (measured: under 35 ms).
/// - The tap is bound to one output. When the app moves to AirPods or HDMI, the tap no longer
///   applies to it. A tap on the app alone would keep it silent there.
/// - The first tap doesn't mute at all. Without permission macOS hands over silence, and playing
///   that back in place of the app would mute it for good. Muting starts once sound was heard.
@MainActor
final class AppVolumeTap: AppVolumeTapping {
    /// Shared with the audio thread.
    private struct Live {
        var gain: Float
        /// Where the last buffer's gain ended, so the next one starts there.
        var current: Float = 0
        var isMuting = false
        var hasHeard = false
        var lastSound = DispatchTime.now().uptimeNanoseconds
    }

    private let live: OSAllocatedUnfairLock<Live>
    private let queue = DispatchQueue(label: "DynamicLedge.app-volume", qos: .userInteractive)
    private let log = Logger(subsystem: Log.subsystem, category: "app-volume")
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var processes: [AudioObjectID] = []
    private var output = AudioDeviceID(kAudioObjectUnknown)
    private(set) var isResting = false

    static var isSupported: Bool {
        if #available(macOS 14.4, *) { true } else { false }
    }

    init(gain: Float) {
        live = OSAllocatedUnfairLock(initialState: Live(gain: gain))
    }

    // No deinit teardown: AppVolumeService stops every tap it drops, and if that were ever missed
    // macOS cleans up when Peeko quits.

    var gain: Float {
        get { live.withLock { $0.gain } }
        set { live.withLock { $0.gain = newValue } }
    }

    var isRunning: Bool { procID != nil }

    var hasHeardSound: Bool { live.withLock { $0.hasHeard } }

    var quietTime: TimeInterval {
        let last = live.withLock { $0.lastSound }
        return TimeInterval(DispatchTime.now().uptimeNanoseconds - last) / 1_000_000_000
    }

    func start(processes: [AudioObjectID], output: AudioDeviceID) -> Bool {
        self.processes = processes
        self.output = output
        live.withLock { $0.hasHeard = false }
        return open(muting: false)
    }

    func rest() {
        guard hasHeardSound, !isResting else { return }
        isResting = open(muting: true)
    }

    func stop() {
        isResting = false
        if let procID {
            // From here macOS plays the app's own sound again.
            AudioDeviceStop(deviceID, procID)
            AudioDeviceDestroyIOProcID(deviceID, procID)
        }
        procID = nil
        if deviceID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(deviceID) }
        deviceID = AudioObjectID(kAudioObjectUnknown)
        if tapID != kAudioObjectUnknown, #available(macOS 14.4, *) { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    /// Sound arrived. The first time, start muting the original; after a rest, note it's awake.
    private func soundArrived(from proc: UUID) {
        guard proc == session else { return }
        isResting = false
        guard !live.withLock({ $0.isMuting }) else { return }
        if !open(muting: true) { log.notice("Couldn't take over the app's sound; it plays as usual") }
    }

    /// Tells a late call from an earlier tap apart from this one's.
    private var session = UUID()

    /// Builds the tap, a private device that reads it and plays to `output`, and starts it. On
    /// any failure everything is taken down again, so the app is heard as usual.
    private func open(muting: Bool) -> Bool {
        stop()
        guard #available(macOS 14.4, *), !processes.isEmpty,
              let outputUID = AudioHW.string(output, AudioHW.address(kAudioDevicePropertyDeviceUID)) else { return false }
        let description = CATapDescription(processes: processes, deviceUID: outputUID, stream: 0)
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = muting ? .mutedWhenTapped : .unmuted
        guard AudioHardwareCreateProcessTap(description, &tapID) == noErr else { return failed("tap") }
        guard let format = SystemAudioTap.format(of: tapID), format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32 else { return failed("format") }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Peeko app volume",
            // The shared prefix keeps it out of Peeko's own list of speakers.
            kAudioAggregateDeviceUIDKey: "\(SystemAudioTap.devicePrefix)volume.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            // Waits for the app to play, so a paused app costs nothing and the Mac can sleep.
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true,
            ]],
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &deviceID) == noErr else { return failed("device") }

        let session = UUID()
        self.session = session
        live.withLock {
            $0.isMuting = muting
            $0.lastSound = DispatchTime.now().uptimeNanoseconds
            if !muting { $0.current = 0 }
        }
        let block = Self.relay(live: live) { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.soundArrived(from: session) } }
        }
        guard AudioDeviceCreateIOProcIDWithBlock(&procID, deviceID, queue, block) == noErr, let procID,
              Self.readOnlyTheTap(deviceID, procID) else { return failed("reader") }
        guard AudioDeviceStart(deviceID, procID) == noErr else { return failed("start") }
        return true
    }

    private func failed(_ step: String) -> Bool {
        log.notice("Couldn't change an app's volume (\(step, privacy: .public))")
        stop()
        return false
    }

    /// The audio thread's work. Made outside the main actor, since it never runs there.
    private nonisolated static func relay(
        live: OSAllocatedUnfairLock<Live>, onSound: @escaping @Sendable () -> Void
    ) -> AudioDeviceIOBlock {
        // Only touched by the block, which runs on one serial queue.
        nonisolated(unsafe) var told = false
        return { _, input, _, output, _ in
            let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            let outputs = UnsafeMutableAudioBufferListPointer(output)
            for buffer in outputs { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }
            // The tap is always last: before it come the output's own inputs, like a headset's microphone.
            guard let tap = inputs.last, let speakers = outputs.first else { return }
            let (start, gain, isMuting) = live.withLock { ($0.current, $0.gain, $0.isMuting) }
            // Until it mutes, the original is still playing: listen, but add nothing.
            let end = isMuting ? gain : 0
            let heard = VolumeMixer.copy(tap, to: speakers, from: isMuting ? start : 0, to: end)
            live.withLock {
                $0.current = end
                if heard { $0.hasHeard = true; $0.lastSound = DispatchTime.now().uptimeNanoseconds }
            }
            if heard, !told { told = true; onSound() }
        }
    }

    /// Switches off every input but the tap, so a headset's microphone is never opened. False,
    /// which gives up on the tap, if there is one and macOS won't.
    private static func readOnlyTheTap(_ device: AudioObjectID, _ proc: AudioDeviceIOProcID) -> Bool {
        let streams = AudioHW.objects(device, AudioHW.address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput)).count
        guard streams > 1 else { return streams == 1 }
        // AudioHardwareIOProcStreamUsage: the proc, a count, then a flag per stream.
        let flags = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn)!
        let size = flags + streams * MemoryLayout<UInt32>.size
        let usage = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<AudioHardwareIOProcStreamUsage>.alignment)
        defer { usage.deallocate() }
        usage.storeBytes(of: unsafeBitCast(proc, to: UnsafeMutableRawPointer.self), as: UnsafeMutableRawPointer.self)
        usage.storeBytes(of: UInt32(streams), toByteOffset: MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mNumberStreams)!, as: UInt32.self)
        for stream in 0..<streams {
            usage.storeBytes(of: stream == streams - 1 ? 1 : 0, toByteOffset: flags + stream * MemoryLayout<UInt32>.size, as: UInt32.self)
        }
        var address = AudioHW.address(kAudioDevicePropertyIOProcStreamUsage, scope: kAudioObjectPropertyScopeInput)
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(size), usage) == noErr
    }
}
