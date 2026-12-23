import Foundation
import Observation

/// Watches the Downloads folder and reports each file once it has finished arriving. Browsers
/// write to a temporary name (.download, .crdownload, .part) and rename at the end, so a new
/// regular name whose size has stopped changing is a finished download.
@MainActor
public final class DownloadsWatcher {
    public var onFinished: ((URL) -> Void)?

    private let folder: URL
    private var source: DispatchSourceFileSystemObject?
    /// Every name in the folder with the file's number on the disk, which a rename keeps.
    private var known: [String: UInt64] = [:]
    private var checkTask: Task<Void, Never>?
    private var opening: Task<Void, Never>?

    public init(folder: URL? = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first) {
        self.folder = folder ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
    }

    public var isRunning: Bool { source != nil || opening != nil }

    public func start() {
        guard source == nil, opening == nil else { return }
        let folder = folder
        // Reading the folder is what asks for Downloads access, once. macOS holds the read until
        // the person answers, so it happens off the main thread: the notch keeps working while
        // the question is up.
        opening = Task { [weak self] in
            let (files, descriptor) = await Task.detached {
                (Self.files(in: folder), open(folder.path, O_EVTONLY))
            }.value
            guard let self, self.opening != nil, !Task.isCancelled else {
                if descriptor >= 0 { close(descriptor) }
                return
            }
            self.opening = nil
            self.known = files
            self.watch(descriptor)
        }
    }

    private func watch(_ descriptor: Int32) {
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.scheduleCheck() }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    public func stop() {
        opening?.cancel()
        opening = nil
        source?.cancel()
        source = nil
        checkTask?.cancel()
        checkTask = nil
    }

    private func scheduleCheck() {
        checkTask?.cancel()
        checkTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.check()
        }
    }

    private func check() {
        let current = Self.files(in: folder)
        let fresh = DownloadRules.arrived(current, known: known)
        known = current
        var waiting = false
        for name in fresh {
            let url = folder.appendingPathComponent(name)
            if DownloadRules.isSettled(url) {
                onFinished?(url)
            } else {
                // Still being written: forget it and look again shortly.
                known[name] = nil
                waiting = true
            }
        }
        if waiting { scheduleCheck() }
    }

    nonisolated private static func files(in folder: URL) -> [String: UInt64] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return Dictionary(uniqueKeysWithValues: names.map { name in
            var info = stat()
            return (name, lstat(folder.appendingPathComponent(name).path, &info) == 0 ? info.st_ino : 0)
        })
    }
}

public enum DownloadRules {
    static let partialExtensions: Set<String> = ["download", "crdownload", "part", "partial", "opdownload", "tmp"]

    /// A visible, non-temporary name.
    public static func isFinishedName(_ name: String) -> Bool {
        guard !name.hasPrefix("."), !name.isEmpty else { return false }
        return !partialExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// Finished names that weren't there before, leaving out a finished file that was only renamed.
    static func arrived(_ current: [String: UInt64], known: [String: UInt64]) -> [String] {
        let finished = Set(known.filter { isFinishedName($0.key) && $0.value != 0 }.values)
        return current.filter { known[$0.key] == nil && isFinishedName($0.key) && !finished.contains($0.value) }.map(\.key)
    }

    /// Exists and wasn't modified in the last second.
    static func isSettled(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
              let modified = values.contentModificationDate else { return false }
        return Date().timeIntervalSince(modified) >= 1
    }
}
