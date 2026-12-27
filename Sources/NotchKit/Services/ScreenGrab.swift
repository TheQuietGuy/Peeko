import AppKit

/// Drag over part of the screen (or press Space for a window) with macOS's own picker.
enum ScreenGrab {
    static var folder: URL {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("Peeko Grabs", isDirectory: true)
    }

    /// The picture's file, or nil when it was cancelled.
    static func area(to folder: URL) async -> URL? {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let url = folder.appendingPathComponent("Grab \(format.string(from: Date())).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-o", url.path]
        return await withCheckedContinuation { done in
            process.terminationHandler = { _ in done.resume(returning: FileManager.default.fileExists(atPath: url.path) ? url : nil) }
            do { try process.run() } catch { process.terminationHandler = nil; done.resume(returning: nil) }
        }
    }
}
