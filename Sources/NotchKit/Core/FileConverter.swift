import AppKit
import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum FileExportFormat: String, CaseIterable, Identifiable, Sendable {
    case png
    case jpeg
    case heic
    case tiff
    case webp
    case gif
    case m4a
    case wav
    case aiff
    case mp4
    case mov
    case docx
    case rtf
    case html
    case txt
    case odt

    public enum Kind: Sendable { case image, audio, video, document }

    public var id: String { rawValue }

    public var kind: Kind {
        switch self {
        case .png, .jpeg, .heic, .tiff, .webp, .gif: .image
        case .m4a, .wav, .aiff: .audio
        case .mp4, .mov: .video
        case .docx, .rtf, .html, .txt, .odt: .document
        }
    }

    public var utType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .heic: return .heic
        case .tiff: return .tiff
        case .webp: return .webP
        case .gif: return .gif
        case .m4a: return .mpeg4Audio
        case .wav: return .wav
        case .aiff: return .aiff
        case .mp4: return .mpeg4Movie
        case .mov: return .quickTimeMovie
        case .docx: return UTType("org.openxmlformats.wordprocessingml.document") ?? .data
        case .rtf: return .rtf
        case .html: return .html
        case .txt: return .plainText
        case .odt: return UTType("org.oasis-open.opendocument.text") ?? .data
        }
    }

    public var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .aiff: return "aif"
        default: return rawValue
        }
    }

    public var displayName: String {
        switch self {
        case .m4a: "M4A (AAC)"
        case .docx: "Word (DOCX)"
        case .txt: "Plain Text"
        case .odt: "OpenDocument (ODT)"
        default: rawValue.uppercased()
        }
    }
}

public enum FileConversionError: Error, LocalizedError {
    case unsupportedSourceFormat
    case failedToReadSource
    case failedToCreateDestination
    case conversionFailed
    case originalFileMissing

    public var errorDescription: String? {
        switch self {
        case .unsupportedSourceFormat: return String(localized: "This file format cannot be converted.")
        case .failedToReadSource: return String(localized: "Could not read the source file.")
        case .failedToCreateDestination: return String(localized: "Could not create the converted file destination.")
        case .conversionFailed: return String(localized: "File conversion failed.")
        case .originalFileMissing: return String(localized: "The original file could not be found.")
        }
    }
}

public enum FileConverter {
    public static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "tiff", "tif", "webp", "gif", "bmp"
    ]
    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac"]
    static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]
    static let documentExtensions: Set<String> = ["docx", "doc", "rtf", "html", "htm", "txt", "odt", "md"]

    /// What a file can be converted as, from its extension.
    static func kind(of url: URL) -> FileExportFormat.Kind? {
        let ext = url.pathExtension.lowercased()
        if supportedImageExtensions.contains(ext) { return .image }
        if audioExtensions.contains(ext) { return .audio }
        if videoExtensions.contains(ext) { return .video }
        if documentExtensions.contains(ext) { return .document }
        return nil
    }

    public static func isConvertible(url: URL) -> Bool {
        kind(of: url) != nil
    }

    /// Formats this Mac can write. macOS reads WebP but can't save it, so WebP is left out.
    /// Sound, video and documents are written by AVFoundation and AppKit, which always can.
    public static let writableFormats: [FileExportFormat] = {
        let types = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])
        return FileExportFormat.allCases.filter { $0.kind != .image || types.contains($0.utType.identifier) }
    }()

    /// What `url` can become: the other formats of its kind, and a video's sound on its own.
    public static func availableExportFormats(for url: URL, writable: [FileExportFormat] = writableFormats) -> [FileExportFormat] {
        guard let kind = kind(of: url) else { return [] }
        let currentExt = url.pathExtension.lowercased()
        return writable.filter { format in
            guard format.kind == kind || (kind == .video && format == .m4a) else { return false }
            if format == .jpeg && (currentExt == "jpg" || currentExt == "jpeg") { return false }
            if format == .tiff && currentExt == "tif" { return false }
            if format == .heic && currentExt == "heif" { return false }
            if format == .aiff && (currentExt == "aif" || currentExt == "aiff") { return false }
            if format == .html && currentExt == "htm" { return false }
            if format == .mp4 && currentExt == "m4v" { return false }
            return format.rawValue != currentExt
        }
    }

    /// Converts any supported file and writes the copy to `destinationFolder`, named as Finder
    /// names copies. The original is never changed. Documents must be converted on the main
    /// thread (AppKit reads HTML with WebKit); everything else can run anywhere.
    public static func convert(
        at sourceURL: URL,
        to format: FileExportFormat,
        destinationFolder: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard fileManager.fileExists(atPath: sourceURL.path) else { throw FileConversionError.originalFileMissing }
        guard availableExportFormats(for: sourceURL, writable: FileExportFormat.allCases).contains(format) else {
            throw FileConversionError.unsupportedSourceFormat
        }
        if format.kind == .image {
            return try convertImage(at: sourceURL, to: format, destinationFolder: destinationFolder, fileManager: fileManager)
        }
        try fileManager.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        let target = TrayActions.unique(in: destinationFolder, name: sourceURL.deletingPathExtension().lastPathComponent,
                                        extension: format.fileExtension, fileManager: fileManager)
        do {
            switch (kind(of: sourceURL), format.kind) {
            case (.video, _): try exportMovie(sourceURL, to: target, format: format)
            case (_, .audio): try convertAudio(sourceURL, to: target, format: format)
            case (_, .document): try convertDocument(sourceURL, to: target, format: format)
            default: throw FileConversionError.unsupportedSourceFormat
            }
        } catch {
            try? fileManager.removeItem(at: target)
            throw error
        }
        return target
    }

    /// Converts an image to the requested format and writes the result to `destinationFolder`.
    /// Guarantees that the original file at `sourceURL` is never modified or removed.
    public static func convertImage(
        at sourceURL: URL,
        to format: FileExportFormat,
        destinationFolder: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard fileManager.fileExists(atPath: sourceURL.path) else {
            throw FileConversionError.originalFileMissing
        }
        guard supportedImageExtensions.contains(sourceURL.pathExtension.lowercased()), format.kind == .image else {
            throw FileConversionError.unsupportedSourceFormat
        }

        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw FileConversionError.failedToReadSource
        }

        try fileManager.createDirectory(at: destinationFolder, withIntermediateDirectories: true)

        // Named as Finder names copies ("Photo 2.png"), so the original is never written over.
        let targetURL = TrayActions.unique(
            in: destinationFolder,
            name: sourceURL.deletingPathExtension().lastPathComponent,
            extension: format.fileExtension,
            fileManager: fileManager
        )

        guard let destination = CGImageDestinationCreateWithURL(targetURL as CFURL, format.utType.identifier as CFString, 1, nil) else {
            throw FileConversionError.failedToCreateDestination
        }

        // From the source, not a decoded image, so the photo's metadata comes along, including
        // which way up it was taken: a phone photo doesn't turn sideways.
        CGImageDestinationAddImageFromSource(destination, source, 0, nil)
        guard CGImageDestinationFinalize(destination) else {
            try? fileManager.removeItem(at: targetURL)
            throw FileConversionError.conversionFailed
        }

        return targetURL
    }

    /// Re-encodes sound: AAC at 256 kb/s for M4A, 16-bit for WAV and AIFF (CD quality).
    static func convertAudio(_ source: URL, to target: URL, format: FileExportFormat) throws {
        let input = try AVAudioFile(forReading: source)
        let processing = input.processingFormat
        var settings: [String: Any] = [
            AVSampleRateKey: processing.sampleRate,
            AVNumberOfChannelsKey: processing.channelCount,
        ]
        switch format {
        case .m4a:
            settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            settings[AVEncoderBitRateKey] = 256_000
        case .wav, .aiff:
            settings[AVFormatIDKey] = kAudioFormatLinearPCM
            settings[AVLinearPCMBitDepthKey] = 16
            settings[AVLinearPCMIsFloatKey] = false
            settings[AVLinearPCMIsBigEndianKey] = format == .aiff
        default:
            throw FileConversionError.unsupportedSourceFormat
        }
        let output = try AVAudioFile(forWriting: target, settings: settings,
                                     commonFormat: processing.commonFormat, interleaved: processing.isInterleaved)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: processing, frameCapacity: 32_768) else {
            throw FileConversionError.conversionFailed
        }
        while input.framePosition < input.length {
            try input.read(into: buffer)
            guard buffer.frameLength > 0 else { break }
            try output.write(from: buffer)
        }
    }

    /// Changes a video's container without re-encoding (fast, no quality lost), or saves just
    /// its sound as M4A.
    static func exportMovie(_ source: URL, to target: URL, format: FileExportFormat) throws {
        let asset = AVURLAsset(url: source)
        let preset = format == .m4a ? AVAssetExportPresetAppleM4A : AVAssetExportPresetPassthrough
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw FileConversionError.unsupportedSourceFormat
        }
        session.outputURL = target
        session.outputFileType = format == .m4a ? .m4a : format == .mp4 ? .mp4 : .mov
        let done = DispatchSemaphore(value: 0)
        // shortcut: waits on this background thread; fine for the tray's one job at a time.
        session.exportAsynchronously { done.signal() }
        done.wait()
        guard session.status == .completed else { throw FileConversionError.conversionFailed }
    }

    /// Word, RTF, HTML, plain text and OpenDocument, through AppKit's own readers and writers.
    static func convertDocument(_ source: URL, to target: URL, format: FileExportFormat) throws {
        let text = try NSAttributedString(url: source, options: [:], documentAttributes: nil)
        let type: NSAttributedString.DocumentType = switch format {
        case .docx: .officeOpenXML
        case .rtf: .rtf
        case .html: .html
        case .odt: .openDocument
        default: .plain
        }
        var attributes: [NSAttributedString.DocumentAttributeKey: Any] = [.documentType: type]
        if type == .plain { attributes[.characterEncoding] = String.Encoding.utf8.rawValue }
        let data = try text.data(from: NSRange(location: 0, length: text.length), documentAttributes: attributes)
        try data.write(to: target, options: .atomic)
    }
}
