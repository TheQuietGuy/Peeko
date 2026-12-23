import AppKit
import PDFKit

/// What the Tray can make from its files: one .zip of them, or one PDF of its PDFs and images.
/// Results are saved next to the first file (or in Downloads when that folder can't be written,
/// like a mounted disk image); originals are never changed.
public enum TrayActions {
    public enum Failure: Error, Equatable {
        case nothingToUse
        case failed
    }

    /// PDFs and images: what Merge PDF can use.
    public static func canMerge(_ url: URL) -> Bool {
        url.isFileURL && [.pdf, .image].contains(FileConverter.kind(of: url))
    }

    /// Compresses the files into one archive, like Finder's Compress: one item keeps its full name
    /// ("Report.pdf.zip"), several go into "Archive.zip".
    public static func zip(_ urls: [URL], fileManager: FileManager = .default) throws -> URL {
        let files = urls.filter { $0.isFileURL && fileManager.fileExists(atPath: $0.path) }
        guard let first = files.first else { throw Failure.nothingToUse }
        let folder = outputFolder(for: first, fileManager: fileManager)
        if files.count == 1 {
            let target = unique(in: folder, name: first.lastPathComponent, extension: "zip", fileManager: fileManager)
            try ditto(Self.archive + [first.path, target.path])
            return target
        }
        // Several files, maybe from different folders: gather them (as clones, which take no
        // space on APFS) under one folder, then compress that.
        let staging = fileManager.temporaryDirectory.appendingPathComponent("DynamicLedge-Zip-" + UUID().uuidString)
        let staged = staging.appendingPathComponent("Archive", isDirectory: true)
        defer { try? fileManager.removeItem(at: staging) }
        try fileManager.createDirectory(at: staged, withIntermediateDirectories: true)
        for file in files {
            let name = file.lastPathComponent
            let copy = unique(in: staged, name: (name as NSString).deletingPathExtension, extension: file.pathExtension, fileManager: fileManager)
            try fileManager.copyItem(at: file, to: copy)
        }
        let target = unique(in: folder, name: "Archive", extension: "zip", fileManager: fileManager)
        try ditto(Self.archive + [staged.path, target.path])
        return target
    }

    /// Puts every page of the PDFs and every image, in order, into one PDF named "Merged.pdf".
    public static func mergePDF(_ urls: [URL], fileManager: FileManager = .default) throws -> URL {
        let files = urls.filter(canMerge)
        guard let first = files.first else { throw Failure.nothingToUse }
        let merged = PDFDocument()
        for file in files {
            if file.pathExtension.lowercased() == "pdf" {
                guard let document = PDFDocument(url: file) else { throw FileToolError("\(file.lastPathComponent) couldn't be read.") }
                guard !document.isLocked else { throw FileToolError("\(file.lastPathComponent) has a password. Use Remove Password first.") }
                for index in 0..<document.pageCount {
                    if let page = document.page(at: index)?.copy() as? PDFPage {
                        merged.insert(page, at: merged.pageCount)
                    }
                }
            } else {
                guard let page = page(of: file) else { throw FileToolError("\(file.lastPathComponent) couldn't be read.") }
                merged.insert(page, at: merged.pageCount)
            }
        }
        guard merged.pageCount > 0 else { throw Failure.nothingToUse }
        let target = unique(in: outputFolder(for: first, fileManager: fileManager), name: "Merged", extension: "pdf", fileManager: fileManager)
        guard merged.write(to: target) else { throw Failure.failed }
        return target
    }

    /// A picture as a PDF page of its own shape, no longer than a sheet of paper: at one point a
    /// pixel, a phone photo would be a page over a metre tall.
    static func page(of file: URL) -> PDFPage? {
        guard let image = NSImage(contentsOf: file), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, 842 / max(image.size.width, image.size.height))
        let box = CGRect(x: 0, y: 0, width: image.size.width * scale, height: image.size.height * scale)
        return PDFPage(image: image, options: [.mediaBox: NSValue(rect: box)])
    }

    /// The file's own folder, or Downloads when that can't be written.
    public static func outputFolder(for file: URL, fileManager: FileManager = .default) -> URL {
        let folder = file.deletingLastPathComponent()
        if fileManager.isWritableFile(atPath: folder.path) { return folder }
        return fileManager.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
    }

    /// `name.ext`, or `name 2.ext` and so on if that's taken, as Finder names copies.
    static func unique(in folder: URL, name: String, extension ext: String, fileManager: FileManager = .default) -> URL {
        func url(_ base: String) -> URL {
            let file = folder.appendingPathComponent(base)
            return ext.isEmpty ? file : file.appendingPathExtension(ext)
        }
        var candidate = url(name)
        var number = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = url("\(name) \(number)")
            number += 1
        }
        return candidate
    }

    /// Compresses, keeping the top folder's name.
    private static let archive = ["-c", "-k", "--sequesterRsrc", "--keepParent"]

    /// The same zip tool Finder uses.
    static func ditto(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = arguments
        // An archive with a password asks for it: with nobody to answer, it fails instead of waiting.
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.failed }
    }
}
